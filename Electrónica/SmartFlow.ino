// ======================================================
// SMART FLOW - ESP32
// ======================================================
#include <Wire.h>
#include <ESP32Servo.h>
#include "HX711.h"

// PIN MAP
#define TRIG_DISPENSER 23
#define ECHO_DISPENSER 34
#define TRIG_WATER 18
#define ECHO_WATER 14
#define SERVO_PIN 13
#define RELAY_PIN 19
#define HX711_DT 17
#define HX711_SCK 16
#define LCD_ADDR 0x27
#define LCD_SDA 21
#define LCD_SCL 22
#define JOY_X 32
#define JOY_Y 33
#define JOY_SW 27
#define BUZZER_PIN 26

Servo myServo;
HX711 balanza;

const float ACTIVATION_DISTANCE = 15.0;
float factor_calibracion = 420000.0;
const float KG_TO_LB = 2.20462;
float ultimo_peso_kg = 0.0;
float FOOD_LOW_LB = 0.50;
float WATER_FULL_DISTANCE = 4.0;
float WATER_EMPTY_DISTANCE = 20.0;
int WATER_LOW_PERCENT = 20;
float ultimo_nivel_agua = 0.0;

const int JOY_LOW = 800;
const int JOY_HIGH = 3300;
bool modoAutomatico = true;
bool manualRequest = false;
unsigned long manualStartTime = 0;
const unsigned long MANUAL_HOLD_TIME = 1000;
bool waitManualCenter = false;
bool lastButtonState = HIGH;
unsigned long lastButtonTime = 0;
const unsigned long BUTTON_DEBOUNCE = 250;

bool pumpState = false;
bool foodLow = false;
bool waterLow = false;
unsigned long lastAlarmTime = 0;
const unsigned long ALARM_INTERVAL = 5000;
unsigned long lastLCDChange = 0;
bool lcdScreen = false;

// LCD DRIVER
#define LCD_BACKLIGHT 0x08
#define ENABLE 0x04
#define REGISTER_SELECT 0x01

void expanderWrite(byte data) {
  Wire.beginTransmission(LCD_ADDR);
  Wire.write(data | LCD_BACKLIGHT);
  Wire.endTransmission();
}
void pulseEnable(byte data) {
  expanderWrite(data | ENABLE);
  delayMicroseconds(1);
  expanderWrite(data & ~ENABLE);
  delayMicroseconds(50);
}
void write4Bits(byte value) {
  expanderWrite(value);
  pulseEnable(value);
}
void lcdSend(byte value, byte mode) {
  byte highNibble = value & 0xF0;
  byte lowNibble = (value << 4) & 0xF0;
  write4Bits(highNibble | mode);
  write4Bits(lowNibble | mode);
}
void lcdCommand(byte value) { lcdSend(value, 0); }
void lcdWriteChar(char value) { lcdSend(value, REGISTER_SELECT); }
void lcdSetCursor(byte column, byte row) {
  byte rowAddress[] = {0x00, 0x40};
  lcdCommand(0x80 | (column + rowAddress[row]));
}
void lcdPrint(const char *text) {
  while (*text) { lcdWriteChar(*text++); }
}
void lcdClear() { lcdCommand(0x01); delay(2); }
void lcdInit() {
  delay(50);
  write4Bits(0x30); delayMicroseconds(4500);
  write4Bits(0x30); delayMicroseconds(4500);
  write4Bits(0x30); delayMicroseconds(150);
  write4Bits(0x20);
  lcdCommand(0x28);
  lcdCommand(0x0C);
  lcdCommand(0x01);
  delay(2);
  lcdCommand(0x06);
}

float measureUltrasonic(int trigPin, int echoPin) {
  digitalWrite(trigPin, LOW);
  delayMicroseconds(3);
  digitalWrite(trigPin, HIGH);
  delayMicroseconds(10);
  digitalWrite(trigPin, LOW);
  long duration = pulseIn(echoPin, HIGH, 30000);
  if (duration == 0) return -1;
  return duration * 0.0343 / 2.0;
}

void setPump(bool state) {
  pumpState = state;
  if (state) {
    pinMode(RELAY_PIN, OUTPUT);
    digitalWrite(RELAY_PIN, LOW);
  } else {
    pinMode(RELAY_PIN, INPUT);
  }
}

float readFoodWeightLb() {
  if (!balanza.is_ready()) {
    Serial.println("HX711 NOT READY");
    return ultimo_peso_kg * KG_TO_LB;
  }
  float lectura = balanza.get_units(5);
  if (lectura > -0.01 && lectura < 0.01) lectura = 0.0;
  if (lectura < 0) lectura = 0.0;
  if (lectura >= 0.0 && lectura < 20.0) ultimo_peso_kg = lectura;
  return ultimo_peso_kg * KG_TO_LB;
}

float calculateWaterPercent(float distance) {
  if (distance <= 0) return ultimo_nivel_agua;
  float percent = (WATER_EMPTY_DISTANCE - distance) / (WATER_EMPTY_DISTANCE - WATER_FULL_DISTANCE) * 100.0;
  if (percent > 100) percent = 100;
  if (percent < 0) percent = 0;
  ultimo_nivel_agua = percent;
  return percent;
}
void beep(int times) {
  for (int i = 0; i < times; i++) {
    digitalWrite(BUZZER_PIN, HIGH);
    delay(150);
    digitalWrite(BUZZER_PIN, LOW);
    delay(150);
  }
}

void checkAlerts(float foodLb, float waterPercent) {
  foodLow = foodLb <= FOOD_LOW_LB;
  waterLow = waterPercent <= WATER_LOW_PERCENT;
  if (!foodLow && !waterLow) {
    digitalWrite(BUZZER_PIN, LOW);
    return;
  }
  if (millis() - lastAlarmTime < ALARM_INTERVAL) return;
  lastAlarmTime = millis();
  if (foodLow && waterLow) {
    Serial.println("ALERT -> FOOD + WATER LOW");
    beep(3);
  } else if (waterLow) {
    Serial.println("ALERT -> WATER LOW");
    beep(2);
  } else if (foodLow) {
    Serial.println("ALERT -> FOOD LOW");
    beep(1);
  }
}

void sendMobileAlert() {
  if (foodLow && waterLow) Serial.println("[APP] FOOD AND WATER LOW");
  else if (foodLow) Serial.println("[APP] FOOD LOW");
  else if (waterLow) Serial.println("[APP] WATER LOW");
}

void automaticControl(float dispenserDistance) {
  if (dispenserDistance > 0 && dispenserDistance <= ACTIVATION_DISTANCE) {
    myServo.write(90);
    setPump(true);
  } else {
    myServo.write(0);
    setPump(false);
  }
}

void readJoystick() {
  int joyX = analogRead(JOY_X);
  int joyY = analogRead(JOY_Y);
  bool buttonState = digitalRead(JOY_SW);

  if (buttonState == LOW && lastButtonState == HIGH && millis() - lastButtonTime > BUTTON_DEBOUNCE) {
    lastButtonTime = millis();
    modoAutomatico = true;
    manualRequest = false;
    waitManualCenter = false;
    setPump(false);
    myServo.write(0);
    Serial.println("AUTOMATIC MODE ENABLED");
    lcdSetCursor(0, 0); lcdPrint("                ");
    lcdSetCursor(0, 0); lcdPrint("MODO AUTOMATICO");
    lcdSetCursor(0, 1); lcdPrint("                ");
    lcdSetCursor(0, 1); lcdPrint("SISTEMA LISTO");
    delay(250);
  }
  lastButtonState = buttonState;

  bool joystickCentered = joyX >= JOY_LOW && joyX <= JOY_HIGH && joyY >= JOY_LOW && joyY <= JOY_HIGH;

  if (modoAutomatico) {
    if (joyX > JOY_HIGH) {
      if (!manualRequest) {
        manualRequest = true;
        manualStartTime = millis();
      }
      if (millis() - manualStartTime >= MANUAL_HOLD_TIME) {
        modoAutomatico = false;
        manualRequest = false;
        waitManualCenter = true;
        setPump(false);
        myServo.write(0);
        Serial.println("MANUAL MODE ENABLED - RELEASE JOYSTICK");
        delay(250);
      }
    } else {
      manualRequest = false;
    }
    return;
  }

  if (waitManualCenter) {
    if (joystickCentered) {
      waitManualCenter = false;
      Serial.println("JOYSTICK CENTERED - MANUAL CONTROLS READY");
    }
    return;
  }

  if (joyX > JOY_HIGH) {
    setPump(true);
    Serial.println("MANUAL -> PUMP ON");
  } else if (joyX < JOY_LOW) {
    setPump(false);
    Serial.println("MANUAL -> PUMP OFF");
  }

  if (joyY > JOY_HIGH) {
    myServo.write(90);
    Serial.println("MANUAL -> SERVO OPEN");
  } else if (joyY < JOY_LOW) {
    myServo.write(0);
    Serial.println("MANUAL -> SERVO CLOSED");
  }
}

void updateLCD(float foodLb, float waterPercent) {
  if (millis() - lastLCDChange > 2500) {
    lastLCDChange = millis();
    lcdScreen = !lcdScreen;
  }
  char line1[17];
  char line2[17];
  if (!lcdScreen) {
    snprintf(line1, sizeof(line1), "Comida: %.2flb", foodLb);
    snprintf(line2, sizeof(line2), "Agua: %.0f%%", waterPercent);
  } else {
    if (modoAutomatico) snprintf(line1, sizeof(line1), "Modo: AUTO");
    else snprintf(line1, sizeof(line1), "Modo: MANUAL");
    if (pumpState) snprintf(line2, sizeof(line2), "Bomba: ON");
    else snprintf(line2, sizeof(line2), "Bomba: OFF");
  }
  lcdSetCursor(0, 0); lcdPrint("                ");
  lcdSetCursor(0, 0); lcdPrint(line1);
  lcdSetCursor(0, 1); lcdPrint("                ");
  lcdSetCursor(0, 1); lcdPrint(line2);
}

void setup() {
  Serial.begin(115200);
  pinMode(TRIG_DISPENSER, OUTPUT);
  pinMode(ECHO_DISPENSER, INPUT);
  pinMode(TRIG_WATER, OUTPUT);
  pinMode(ECHO_WATER, INPUT);
  pinMode(RELAY_PIN, INPUT);
  myServo.setPeriodHertz(50);
  myServo.attach(SERVO_PIN, 500, 2400);
  myServo.write(0);
  pinMode(JOY_SW, INPUT_PULLUP);
  pinMode(BUZZER_PIN, OUTPUT);
  digitalWrite(BUZZER_PIN, LOW);
  balanza.begin(HX711_DT, HX711_SCK);
  balanza.set_scale(factor_calibracion);
  delay(500);
  if (balanza.is_ready()) {
    balanza.tare();
    Serial.println("HX711 READY");
  } else {
    Serial.println("HX711 NOT READY");
  }
  Wire.begin(LCD_SDA, LCD_SCL);
  lcdInit();
  lcdSetCursor(0, 0); lcdPrint("SMART FLOW");
  lcdSetCursor(0, 1); lcdPrint("SYSTEM READY");
  delay(1500);
  lcdClear();
  Serial.println("SMART FLOW");
  Serial.println("SYSTEM STARTED");
  Serial.println("JOYSTICK: HOLD UP 1 SEC = MANUAL / PRESS CENTER = AUTO");
  Serial.println("COMMANDS: B = BUZZER / T = TARE / + / - = CALIBRATION");
}

void loop() {
  readJoystick();
  float dispenserDistance = measureUltrasonic(TRIG_DISPENSER, ECHO_DISPENSER);
  delay(30);
  float waterDistance = measureUltrasonic(TRIG_WATER, ECHO_WATER);
  if (modoAutomatico) automaticControl(dispenserDistance);
  float foodLb = readFoodWeightLb();
  float waterPercent = calculateWaterPercent(waterDistance);
  checkAlerts(foodLb, waterPercent);
  sendMobileAlert();
  updateLCD(foodLb, waterPercent);

  Serial.print("Disp: "); Serial.print(dispenserDistance);
  Serial.print(" cm | WaterDist: "); Serial.print(waterDistance);
  Serial.print(" cm | Food: "); Serial.print(foodLb, 2);
  Serial.print(" lb | Water: "); Serial.print(waterPercent, 0);
  Serial.print("% | Mode: "); Serial.print(modoAutomatico ? "AUTO" : "MANUAL");
  Serial.print(" | Pump: "); Serial.println(pumpState ? "ON" : "OFF");

  if (Serial.available()) {
    char command = Serial.read();
    if (command == 'b' || command == 'B') {
      Serial.println("BUZZER TEST"); beep(2);
    } else if (command == 't' || command == 'T') {
      if (balanza.is_ready()) {
        balanza.tare();
        ultimo_peso_kg = 0.0;
        Serial.println("TARE COMPLETED");
      } else Serial.println("HX711 NOT READY");
    } else if (command == '+') {
      factor_calibracion += 5000;
      balanza.set_scale(factor_calibracion);
      Serial.print("Calibration: "); Serial.println(factor_calibracion);
    } else if (command == '-') {
      factor_calibracion -= 5000;
      balanza.set_scale(factor_calibracion);
      Serial.print("Calibration: "); Serial.println(factor_calibracion);
    }
  }
  delay(100);
}