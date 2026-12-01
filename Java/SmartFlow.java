import java.util.Scanner;

public class SmartFlow {

    static final double ACTIVATION_DISTANCE = 15.0;
    static final double KG_TO_LB = 2.20462;
    static double FOOD_LOW_LB = 0.50;
    static double WATER_FULL_DISTANCE = 4.0;
    static double WATER_EMPTY_DISTANCE = 20.0;
    static int WATER_LOW_PERCENT = 20;
    static double lastWeightKg = 0.0;
    static double lastWaterLevel = 0.0;
    static boolean automaticMode = true;
    static boolean pumpState = false;
    static boolean foodLow = false;
    static boolean waterLow = false;
    static int servoPosition = 0;
    static double dispenserDistance = 30.0;
    static double waterDistance = 10.0;
    static double simulatedWeightKg = 0.0;

    static void setPump(boolean state) {
        pumpState = state;
        System.out.println("PUMP -> " + (state ? "ON" : "OFF"));
    }

    static void setServo(int position) {
        servoPosition = position;
        System.out.println("SERVO -> " + position + " degrees");
    }

    static double readFoodWeightLb() {
        double reading = simulatedWeightKg;
        if (reading > -0.01 && reading < 0.01) reading = 0.0;
        if (reading < 0) reading = 0.0;
        if (reading >= 0 && reading < 20) lastWeightKg = reading;
        return lastWeightKg * KG_TO_LB;
    }

    static double calculateWaterPercent(double distance) {
        if (distance <= 0) return lastWaterLevel;
        double percent = (WATER_EMPTY_DISTANCE - distance) / (WATER_EMPTY_DISTANCE - WATER_FULL_DISTANCE) * 100.0;
        if (percent > 100) percent = 100;
        if (percent < 0) percent = 0;
        lastWaterLevel = percent;
        return percent;
    }

    static void checkAlerts(double foodLb, double waterPercent) {
        foodLow = foodLb <= FOOD_LOW_LB;
        waterLow = waterPercent <= WATER_LOW_PERCENT;
        if (foodLow && waterLow) System.out.println("ALERT -> FOOD + WATER LOW");
        else if (waterLow) System.out.println("ALERT -> WATER LOW");
        else if (foodLow) System.out.println("ALERT -> FOOD LOW");
    }

    static void automaticControl(double distance) {
        if (distance > 0 && distance <= ACTIVATION_DISTANCE) {
            setServo(90);
            setPump(true);
        } else {
            setServo(0);
            setPump(false);
        }
    }

    public static void main(String[] args) {
        Scanner scanner = new Scanner(System.in);
        System.out.println("SMART FLOW - SYSTEM STARTED");
        while (true) {
            System.out.print("Dispenser distance (cm): ");
            dispenserDistance = scanner.nextDouble();
            System.out.print("Water distance (cm): ");
            waterDistance = scanner.nextDouble();
            System.out.print("Food weight (kg): ");
            simulatedWeightKg = scanner.nextDouble();

            if (automaticMode) automaticControl(dispenserDistance);
            double foodLb = readFoodWeightLb();
            double waterPercent = calculateWaterPercent(waterDistance);
            checkAlerts(foodLb, waterPercent);
            System.out.printf("Food: %.2f lb | Water: %.0f%% | Pump: %s%n", foodLb, waterPercent, pumpState ? "ON" : "OFF");

            System.out.print("Continue? true/false: ");
            if (!scanner.nextBoolean()) break;
        }
        scanner.close();
        System.out.println("SMART FLOW FINISHED");
    }
}

import java.util.Scanner;

public class SmartFlow {

    static final double ACTIVATION_DISTANCE = 15.0;
    static final double KG_TO_LB = 2.20462;
    static double FOOD_LOW_LB = 0.50;
    static double WATER_FULL_DISTANCE = 4.0;
    static double WATER_EMPTY_DISTANCE = 20.0;
    static int WATER_LOW_PERCENT = 20;
    static double lastWeightKg = 0.0;
    static double lastWaterLevel = 0.0;
    static boolean automaticMode = true;
    static boolean pumpState = false;
    static boolean foodLow = false;
    static boolean waterLow = false;
    static int servoPosition = 0;
    static double dispenserDistance = 30.0;
    static double waterDistance = 10.0;
    static double simulatedWeightKg = 0.0;

    static void setPump(boolean state) {
        pumpState = state;
        System.out.println("PUMP -> " + (state ? "ON" : "OFF"));
    }

    static void setServo(int position) {
        servoPosition = position;
        System.out.println("SERVO -> " + position + " degrees");
    }

    static double readFoodWeightLb() {
        double reading = simulatedWeightKg;
        if (reading > -0.01 && reading < 0.01) reading = 0.0;
        if (reading < 0) reading = 0.0;
        if (reading >= 0 && reading < 20) lastWeightKg = reading;
        return lastWeightKg * KG_TO_LB;
    }

    static double calculateWaterPercent(double distance) {
        if (distance <= 0) return lastWaterLevel;
        double percent = (WATER_EMPTY_DISTANCE - distance) / (WATER_EMPTY_DISTANCE - WATER_FULL_DISTANCE) * 100.0;
        if (percent > 100) percent = 100;
        if (percent < 0) percent = 0;
        lastWaterLevel = percent;
        return percent;
    }

    static void checkAlerts(double foodLb, double waterPercent) {
        foodLow = foodLb <= FOOD_LOW_LB;
        waterLow = waterPercent <= WATER_LOW_PERCENT;
        if (foodLow && waterLow) System.out.println("ALERT -> FOOD + WATER LOW");
        else if (waterLow) System.out.println("ALERT -> WATER LOW");
        else if (foodLow) System.out.println("ALERT -> FOOD LOW");
    }

    static void automaticControl(double distance) {
        if (distance > 0 && distance <= ACTIVATION_DISTANCE) {
            setServo(90);
            setPump(true);
        } else {
            setServo(0);
            setPump(false);
        }
    }

    public static void main(String[] args) {
        Scanner scanner = new Scanner(System.in);
        System.out.println("SMART FLOW - SYSTEM STARTED");
        while (true) {
            System.out.print("Dispenser distance (cm): ");
            dispenserDistance = scanner.nextDouble();
            System.out.print("Water distance (cm): ");
            waterDistance = scanner.nextDouble();
            System.out.print("Food weight (kg): ");
            simulatedWeightKg = scanner.nextDouble();

            if (automaticMode) automaticControl(dispenserDistance);
            double foodLb = readFoodWeightLb();
            double waterPercent = calculateWaterPercent(waterDistance);
            checkAlerts(foodLb, waterPercent);
            System.out.printf("Food: %.2f lb | Water: %.0f%% | Pump: %s%n", foodLb, waterPercent, pumpState ? "ON" : "OFF");

            System.out.print("Continue? true/false: ");
            if (!scanner.nextBoolean()) break;
        }
        scanner.close();
        System.out.println("SMART FLOW FINISHED");
    }
}