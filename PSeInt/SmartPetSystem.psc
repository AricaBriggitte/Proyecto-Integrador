#include <Wire.h>
#include <ESP32Servo.h>
#include "HX711.h"

// ======================================================
// PIN MAP
// ======================================================

// Ultrasonic 1 - Automatic dispenser
#define TRIG_DISPENSER 23
#define ECHO_DISPENSER 34

// Ultrasonic 2 - Water level
#define TRIG_WATER 18
#define ECHO_WATER 14

// Servo
#define SERVO_PIN 13

// Relay / Pump
#define RELAY_PIN 19

// HX711
#define HX711_DT 17
#define HX711_SCK 16

// LCD I2C
#define LCD_ADDR 0x27
#define LCD_SDA 21
#define LCD_SCL 22

// Joystick
#define JOY_X 32
#define JOY_Y 33
#define JOY_SW 27

// Buzzer
#define BUZZER_PIN 26

// ======================================================
// OBJECTS
// ======================================================

Servo myServo;
HX711 balanza;

// ======================================================
// GENERAL SETTINGS
// ======================================================

const float ACTIVATION_DISTANCE = 15.0;

// Scale calibration
float factor_calibracion = 420000.0;

const float KG_TO_LB = 2.20462;

float ultimo_peso_kg = 0.0;

// ======================================================
// FOOD ALERT
// ======================================================

// Adjust later
float FOOD_LOW_LB = 0.50;

// ======================================================
// WATER LEVEL
// ======================================================

// Adjust after measuring your real container
float WATER_FULL_DISTANCE = 4.0;
float WATER_EMPTY_DISTANCE = 20.0;

int WATER_LOW_PERCENT = 20;

float ultimo_nivel_agua = 0.0;

// ======================================================
// JOYSTICK SETTINGS
// ======================================================

// ESP32 ADC range: approximately 0 - 4095
const int JOY_LOW = 800;
const int JOY_HIGH = 3300;

// System starts in automatic mode
bool modoAutomatico = true;

// Manual entry:
// hold joystick UP for 1 second
bool manualRequest = false;
unsigned long manualStartTime = 0;
const unsigned long MANUAL_HOLD_TIME = 1000;

// After entering manual, wait until joystick returns to center
bool waitManualCenter = false;

// Button debounce
bool lastButtonState = HIGH;
unsigned long lastButtonTime = 0;
const unsigned long BUTTON_DEBOUNCE = 250;

// ======================================================
// SYSTEM STATE
// ======================================================

bool pumpState = false;

bool foodLow = false;
bool waterLow = false;

unsigned long lastAlarmTime = 0;
const unsigned long ALARM_INTERVAL = 5000;

unsigned long lastLCDChange = 0;
bool lcdScreen = false;

// ======================================================
// LCD LOW LEVEL DRIVER
// ======================================================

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

void lcdCommand(byte value) {

  lcdSend(value, 0);
}

void lcdWriteChar(char value) {

  lcdSend(value, REGISTER_SELECT);
}

void lcdSetCursor(byte column, byte row) {

  byte rowAddress[] = {
    0x00,
    0x40
  };

  lcdCommand(
    0x80 |
    (column + rowAddress[row])
  );
}

void lcdPrint(const char *text) {

  while (*text) {

    lcdWriteChar(*text++);
  }
}

void lcdClear() {

  lcdCommand(0x01);

  delay(2);
}

void lcdInit() {

  delay(50);

  write4Bits(0x30);
  delayMicroseconds(4500);

  write4Bits(0x30);
  delayMicroseconds(4500);

  write4Bits(0x30);
  delayMicroseconds(150);

  write4Bits(0x20);

  lcdCommand(0x28);
  lcdCommand(0x0C);
  lcdCommand(0x01);

  delay(2);

  lcdCommand(0x06);
}

// ======================================================
// ULTRASONIC
// ======================================================

float measureUltrasonic(
  int trigPin,
  int echoPin
) {

  digitalWrite(trigPin, LOW);

  delayMicroseconds(3);

  digitalWrite(trigPin, HIGH);

  delayMicroseconds(10);

  digitalWrite(trigPin, LOW);

  long duration =
    pulseIn(
      echoPin,
      HIGH,
      30000
    );

  if (duration == 0) {

    return -1;
  }

  return
    duration *
    0.0343 /
    2.0;
}

// ======================================================
// PUMP / RELAY
// ======================================================

void setPump(bool state) {

pumpState = state;

  if (state) {

    // This is the relay logic that worked
    // correctly in your project

    pinMode(
      RELAY_PIN,
      OUTPUT
    );

    digitalWrite(
      RELAY_PIN,
      LOW
    );

  } else {

    // OFF logic that previously worked
    pinMode(
      RELAY_PIN,
      INPUT
    );
  }
}

// ======================================================
// FOOD WEIGHT
// ======================================================

float readFoodWeightLb() {

  if (!balanza.is_ready()) {

    Serial.println(
      "HX711 NOT READY"
    );

    return
      ultimo_peso_kg *
      KG_TO_LB;
  }

  float lectura =
    balanza.get_units(5);

  // Ignore tiny values around zero
  if (
    lectura > -0.01 &&
    lectura < 0.01
  ) {

    lectura = 0.0;
  }

  // Don't display negative food weight
  if (lectura < 0) {

    lectura = 0.0;
  }

  // Reasonable safety range
  if (
    lectura >= 0.0 &&
    lectura < 20.0
  ) {

    ultimo_peso_kg =
      lectura;
  }
return
    ultimo_peso_kg *
    KG_TO_LB;
}

// ======================================================
// WATER LEVEL
// ======================================================

float calculateWaterPercent(
  float distance
) {

  if (distance <= 0) {

    return
      ultimo_nivel_agua;
  }

  float percent =
    (
      WATER_EMPTY_DISTANCE -
      distance
    )
    /
    (
      WATER_EMPTY_DISTANCE -
      WATER_FULL_DISTANCE
    )
    *
    100.0;

  if (percent > 100) {

    percent = 100;
  }

  if (percent < 0) {

    percent = 0;
  }

  ultimo_nivel_agua =
    percent;

  return percent;
}

// ======================================================
// BUZZER
// ======================================================

void beep(
  int times
) {

  for (
    int i = 0;
    i < times;
    i++
  ) {

    digitalWrite(
      BUZZER_PIN,
      HIGH
    );
delay(150);

    digitalWrite(
      BUZZER_PIN,
      LOW
    );

    delay(150);
  }
}

// ======================================================
// ALERTS
// ======================================================

void checkAlerts(
  float foodLb,
  float waterPercent
) {

  foodLow =
    foodLb <= FOOD_LOW_LB;

  waterLow =
    waterPercent <=
    WATER_LOW_PERCENT;

  if (
    !foodLow &&
    !waterLow
  ) {

    digitalWrite(
      BUZZER_PIN,
      LOW
    );

    return;
  }

  // Prevent continuous beeping
  if (
    millis() -
    lastAlarmTime <
    ALARM_INTERVAL
  ) {

    return;
  }

  lastAlarmTime =
    millis();

  // Food + water low
  if (
    foodLow &&
    waterLow
  ) {

    Serial.println(
      "ALERT -> FOOD + WATER LOW"
    );

    beep(3);
  }

  // Water low
  else if (waterLow) {

    Serial.println(
      "ALERT -> WATER LOW"
    );

    beep(2);
  }

// Food low
  else if (foodLow) {

    Serial.println(
      "ALERT -> FOOD LOW"
    );

    beep(1);
  }
}

// ======================================================
// MOBILE APP PLACEHOLDER
// ======================================================

void sendMobileAlert() {

  /*
    This part will later communicate
    with your mobile application.

    For now it only reports
    the alert in Serial Monitor.
  */

  if (
    foodLow &&
    waterLow
  ) {

    Serial.println(
      "[APP] FOOD AND WATER LOW"
    );

  } else if (foodLow) {

    Serial.println(
      "[APP] FOOD LOW"
    );

  } else if (waterLow) {

    Serial.println(
      "[APP] WATER LOW"
    );
  }
}

// ======================================================
// AUTOMATIC MODE
// ======================================================

void automaticControl(
  float dispenserDistance
) {

  // Sensor detects hand / object
  if (
    dispenserDistance > 0 &&
    dispenserDistance <=
    ACTIVATION_DISTANCE
  ) {

    // Open feeder
    myServo.write(90);

    // Activate water pump
    setPump(true);

  } else {

    // Close feeder
    myServo.write(0);

    // Stop water pump
    setPump(false);
  }
}

// ======================================================
// JOYSTICK
// ======================================================

void readJoystick() {

  int joyX =
    analogRead(JOY_X);

  int joyY =
    analogRead(JOY_Y);

  bool buttonState =
    digitalRead(JOY_SW);

  // ====================================================
  // CENTRAL BUTTON -> AUTOMATIC MODE
  // ====================================================

  if (
    buttonState == LOW &&
    lastButtonState == HIGH &&
    millis() -
    lastButtonTime >
    BUTTON_DEBOUNCE
  ) {

    lastButtonTime =
      millis();

    modoAutomatico =
      true;

    manualRequest =
      false;

    waitManualCenter =
      false;

    // Stop manual outputs.
    // Automatic mode will take control again
    // immediately in the main loop.

    setPump(false);
    myServo.write(0);

    Serial.println();
    Serial.println(
      "======================"
    );
    Serial.println(
      "AUTOMATIC MODE ENABLED"
    );
    Serial.println(
      "======================"
    );

    // Immediate LCD confirmation
    lcdSetCursor(0, 0);
    lcdPrint(
      "                "
    );

lcdSetCursor(0, 0);
    lcdPrint(
      "MODO AUTOMATICO"
    );

    lcdSetCursor(0, 1);
    lcdPrint(
      "                "
    );

    lcdSetCursor(0, 1);
    lcdPrint(
      "SISTEMA LISTO"
    );

    delay(250);
  }

  lastButtonState =
    buttonState;

  // ====================================================
  // DETECT CENTER
  // ====================================================

  bool joystickCentered =
    joyX >= JOY_LOW &&
    joyX <= JOY_HIGH &&
    joyY >= JOY_LOW &&
    joyY <= JOY_HIGH;

  // ====================================================
  // AUTOMATIC -> HOLD UP FOR MANUAL
  // ====================================================

  if (modoAutomatico) {

    // Physical UP on your joystick
    // corresponds to joyX HIGH
    if (joyX > JOY_HIGH) {

      if (!manualRequest) {

        manualRequest = true;

        manualStartTime =
          millis();
      }

      if (
        millis() -
        manualStartTime >=
        MANUAL_HOLD_TIME
      ) {

        modoAutomatico =
          false;

        manualRequest =
          false;

        // Important:
        // wait until the joystick returns to center
        // before accepting pump/servo commands.

        waitManualCenter =
          true;

        setPump(false);
        myServo.write(0);

Serial.println();
        Serial.println(
          "======================"
        );
        Serial.println(
          "MANUAL MODE ENABLED"
        );
        Serial.println(
          "RELEASE JOYSTICK"
        );
        Serial.println(
          "======================"
        );

        delay(250);
      }

    } else {

      manualRequest =
        false;
    }

    // While automatic mode is active,
    // joystick does not control pump or servo.

    return;
  }

  // ====================================================
  // JUST ENTERED MANUAL
  // ====================================================

  if (waitManualCenter) {

    if (joystickCentered) {

      waitManualCenter =
        false;

      Serial.println(
        "JOYSTICK CENTERED"
      );

      Serial.println(
        "MANUAL CONTROLS READY"
      );
    }

    return;
  }

  // ====================================================
  // MANUAL CONTROLS
  // ====================================================

  // ----------------------------------------------------
  // UP -> PUMP ON
  // ----------------------------------------------------

  if (joyX > JOY_HIGH) {

    setPump(true);

    Serial.println(
      "MANUAL -> PUMP ON"
    );
  }

// ----------------------------------------------------
  // DOWN -> PUMP OFF
  // ----------------------------------------------------

  else if (joyX < JOY_LOW) {

    setPump(false);

    Serial.println(
      "MANUAL -> PUMP OFF"
    );
  }

  // ----------------------------------------------------
  // RIGHT -> SERVO OPEN
  // ----------------------------------------------------

  if (joyY > JOY_HIGH) {

    myServo.write(90);

    Serial.println(
      "MANUAL -> SERVO OPEN"
    );
  }

  // ----------------------------------------------------
  // LEFT -> SERVO CLOSED
  // ----------------------------------------------------

  else if (joyY < JOY_LOW) {

    myServo.write(0);

    Serial.println(
      "MANUAL -> SERVO CLOSED"
    );
  }
}

// ======================================================
// LCD
// ======================================================

void updateLCD(
  float foodLb,
  float waterPercent
) {

  // Alternate screen every 2.5 seconds
  if (
    millis() -
    lastLCDChange >
    2500
  ) {

    lastLCDChange =
      millis();

    lcdScreen =
      !lcdScreen;
  }

  char line1[17];
  char line2[17];

  // ====================================================
  // SCREEN 1
  // FOOD + WATER
  // ====================================================

  if (!lcdScreen) {

    snprintf(
      line1,
      sizeof(line1),
      "Comida: %.2flb",
      foodLb
    );

    snprintf(
      line2,
      sizeof(line2),
      "Agua: %.0f%%",
      waterPercent
    );
  }

  // ====================================================
  // SCREEN 2
  // MODE + PUMP
  // ====================================================

  else {

if (modoAutomatico) {

      snprintf(
        line1,
        sizeof(line1),
        "Modo: AUTO"
      );

    } else {

      snprintf(
        line1,
        sizeof(line1),
        "Modo: MANUAL"
      );
    }

    if (pumpState) {

      snprintf(
        line2,
        sizeof(line2),
        "Bomba: ON"
      );

    } else {

      snprintf(
        line2,
        sizeof(line2),
        "Bomba: OFF"
      );
    }
  }

  // Clear and print line 1
  lcdSetCursor(0, 0);

  lcdPrint(
    "                "
  );

  lcdSetCursor(0, 0);

  lcdPrint(line1);

  // Clear and print line 2
  lcdSetCursor(0, 1);

  lcdPrint(
    "                "
  );

  lcdSetCursor(0, 1);

  lcdPrint(line2);
}

// ======================================================
// SETUP
// ======================================================

void setup() {

  Serial.begin(115200);

  // ====================================================
  // ULTRASONIC 1
  // ====================================================

  pinMode(
    TRIG_DISPENSER,
    OUTPUT
  );

  pinMode(
    ECHO_DISPENSER,
    INPUT
  );

  // ====================================================
  // ULTRASONIC 2
  // ====================================================

  pinMode(
    TRIG_WATER,
    OUTPUT
  );

  pinMode(
    ECHO_WATER,
    INPUT
  );

  // ====================================================
  // RELAY
  // ====================================================

  pinMode(
    RELAY_PIN,
    INPUT
  );

  // ====================================================
  // SERVO
  // ====================================================

  myServo.setPeriodHertz(50);

  myServo.attach(
    SERVO_PIN,
    500,
    2400
  );

  myServo.write(0);

  // ====================================================
  // JOYSTICK BUTTON
  // ====================================================

  pinMode(
    JOY_SW,
    INPUT_PULLUP
  );

  // ====================================================
  // BUZZER
  // ====================================================

  pinMode(
    BUZZER_PIN,
    OUTPUT
  );

  digitalWrite(
    BUZZER_PIN,
    LOW
  );

  // ====================================================
  // HX711
  // ====================================================

  balanza.begin(
    HX711_DT,
    HX711_SCK
  );

  balanza.set_scale(
    factor_calibracion
  );

  delay(500);

  if (balanza.is_ready()) {

    balanza.tare();

    Serial.println(
      "HX711 READY"
    );
} else {

    Serial.println(
      "HX711 NOT READY"
    );
  }

  // ====================================================
  // LCD
  // ====================================================

  Wire.begin(
    LCD_SDA,
    LCD_SCL
  );

  lcdInit();

  lcdSetCursor(0, 0);

  lcdPrint(
    "SMART PET"
  );

  lcdSetCursor(0, 1);

  lcdPrint(
    "SYSTEM READY"
  );

  delay(1500);

  lcdClear();

  // ====================================================
  // START MESSAGE
  // ====================================================

  Serial.println();
  Serial.println(
    "SMART PET SYSTEM"
  );

  Serial.println(
    "SYSTEM STARTED"
  );

  Serial.println(
    "BAUD = 115200"
  );

  Serial.println();

  Serial.println(
    "JOYSTICK:"
  );

  Serial.println(
    "HOLD UP 1 SEC = MANUAL"
  );

  Serial.println(
    "PRESS CENTER = AUTO"
  );

  Serial.println();

  Serial.println(
    "SERIAL COMMANDS:"
  );

  Serial.println(
    "B = TEST BUZZER"
  );

  Serial.println(
    "T = TARE SCALE"
  );

  Serial.println(
    "+ / - = SCALE CALIBRATION"
  );

  Serial.println();
}

// ======================================================
// LOOP
// ======================================================

void loop() {

  // ====================================================
  // JOYSTICK
  // ====================================================

  readJoystick();

  // ====================================================
  // ULTRASONIC 1
  // ====================================================

  float dispenserDistance =
    measureUltrasonic(
      TRIG_DISPENSER,
      ECHO_DISPENSER
    );

  // Separation to prevent interference
  delay(30);

  // ====================================================
  // ULTRASONIC 2
  // ====================================================

  float waterDistance =
    measureUltrasonic(
      TRIG_WATER,
      ECHO_WATER
    );

  // ====================================================
  // AUTOMATIC CONTROL
  // ====================================================

  if (modoAutomatico) {

    automaticControl(
      dispenserDistance
    );
  }

// ====================================================
  // FOOD WEIGHT
  // ====================================================

  float foodLb =
    readFoodWeightLb();

  // ====================================================
  // WATER LEVEL
  // ====================================================

  float waterPercent =
    calculateWaterPercent(
      waterDistance
    );

  // ====================================================
  // ALERTS
  // ====================================================

  checkAlerts(
    foodLb,
    waterPercent
  );

  sendMobileAlert();

  // ====================================================
  // LCD
  // ====================================================

  updateLCD(
    foodLb,
    waterPercent
  );

  // ====================================================
  // SERIAL MONITOR
  // ====================================================

  Serial.print(
    "Disp: "
  );

  Serial.print(
    dispenserDistance
  );

  Serial.print(
    " cm | WaterDist: "
  );

  Serial.print(
    waterDistance
  );

  Serial.print(
    " cm | Food: "
  );

  Serial.print(
    foodLb,
    2
  );

Serial.print(
    " lb | Water: "
  );

  Serial.print(
    waterPercent,
    0
  );

  Serial.print(
    "% | Mode: "
  );

  if (modoAutomatico) {

    Serial.print(
      "AUTO"
    );

  } else {

    Serial.print(
      "MANUAL"
    );
  }

  Serial.print(
    " | Pump: "
  );

  if (pumpState) {

    Serial.println(
      "ON"
    );

  } else {

    Serial.println(
      "OFF"
    );
  }

  // ====================================================
  // SERIAL COMMANDS
  // ====================================================

  if (Serial.available()) {

    char command =
      Serial.read();

    // --------------------------------------------------
    // BUZZER TEST
    // --------------------------------------------------

    if (
      command == 'b' ||
      command == 'B'
    ) {

      Serial.println(
        "BUZZER TEST"
      );

      beep(2);
    }

    // --------------------------------------------------
    // TARE SCALE
    // --------------------------------------------------

    else if (
      command == 't' ||
      command == 'T'
    ) {

      if (balanza.is_ready()) {

        balanza.tare();

        ultimo_peso_kg =
          0.0;

        Serial.println(
          "TARE COMPLETED"
        );

      } else {

        Serial.println(
          "HX711 NOT READY"
        );
      }
    }

    // --------------------------------------------------
    // SCALE +
    // --------------------------------------------------

    else if (
      command == '+'
    ) {

      factor_calibracion +=
        5000;

      balanza.set_scale(
        factor_calibracion
      );

      Serial.print(
        "Calibration: "
      );

      Serial.println(
        factor_calibracion
      );
    }

    // --------------------------------------------------
    // SCALE -
    // --------------------------------------------------

    else if (
      command == '-'
    ) {

factor_calibracion -=
        5000;

      balanza.set_scale(
        factor_calibracion
      );

      Serial.print(
        "Calibration: "
      );

      Serial.println(
        factor_calibracion
      );
    }
  }

  delay(100);
}
