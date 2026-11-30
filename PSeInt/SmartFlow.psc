Algoritmo SmartFlow
    Definir dispenserDist, waterDist, pesoKg, comidaLb, aguaPorcentaje Como Real
    Definir modoAutomatico, bomba, comidaBaja, aguaBaja Como Logico
    Definir continuar Como Caracter
    Definir ACTIVACION Como Real
    ACTIVACION <- 15
    modoAutomatico <- Verdadero
    bomba <- Falso

    Escribir "SMART FLOW - SISTEMA INICIADO"
    Escribir "MODO AUTOMATICO"

    Repetir
        Escribir "Ingrese distancia dispensador (cm): "
        Leer dispenserDist
        Escribir "Ingrese distancia agua (cm): "
        Leer waterDist
        Escribir "Ingrese peso comida (kg): "
        Leer pesoKg

        // MODO AUTOMATICO
        Si modoAutomatico Entonces
            Si dispenserDist > 0 Y dispenserDist <= ACTIVACION Entonces
                Escribir "SERVO -> 90 grados ABIERTO"
                bomba <- Verdadero
                Escribir "BOMBA -> ON"
            SiNo
                Escribir "SERVO -> 0 grados CERRADO"
                bomba <- Falso
                Escribir "BOMBA -> OFF"
            FinSi
        FinSi

        // PESO COMIDA A LB
        comidaLb <- pesoKg * 2.20462
        Escribir "Comida: ", comidaLb, " lb"

        // NIVEL AGUA EN %
        aguaPorcentaje <- (20 - waterDist) / (20 - 4) * 100
        Si aguaPorcentaje > 100 Entonces
            aguaPorcentaje <- 100
        FinSi
        Si aguaPorcentaje < 0 Entonces
            aguaPorcentaje <- 0
        FinSi
        Escribir "Agua: ", aguaPorcentaje, " %"

        // ALERTAS
        comidaBaja <- comidaLb <= 0.50
        aguaBaja <- aguaPorcentaje <= 20

        Si comidaBaja Y aguaBaja Entonces
            Escribir "ALERTA -> COMIDA + AGUA BAJA - BEEP 3 VECES"
        SiNo
            Si aguaBaja Entonces
                Escribir "ALERTA -> AGUA BAJA - BEEP 2 VECES"
            SiNo
                Si comidaBaja Entonces
                    Escribir "ALERTA -> COMIDA BAJA - BEEP 1 VEZ"
                FinSi
            FinSi
        FinSi

        Escribir "Modo: ", modoAutomatico, " | Bomba: ", bomba
        Escribir "¿Continuar? (s/n): "
        Leer continuar
    Hasta Que continuar = "n" O continuar = "N"

    Escribir "SMART FLOW FINALIZADO"
FinAlgoritmo
