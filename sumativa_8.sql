

/* =====================================================
   CASO 1 – TRIGGER
===================================================== */

CREATE OR REPLACE TRIGGER trg_total_consumos
AFTER INSERT OR UPDATE OR DELETE ON consumo
FOR EACH ROW
BEGIN
    -- INSERT
    IF INSERTING THEN
        UPDATE total_consumos
        SET monto_consumos = monto_consumos + :NEW.monto
        WHERE id_huesped = :NEW.id_huesped;

        -- Si no existe el huésped, lo crea
        IF SQL%ROWCOUNT = 0 THEN
            INSERT INTO total_consumos (id_huesped, monto_consumos)
            VALUES (:NEW.id_huesped, :NEW.monto);
        END IF;
    END IF;

    -- UPDATE
    IF UPDATING THEN
        UPDATE total_consumos
        SET monto_consumos = monto_consumos - :OLD.monto + :NEW.monto
        WHERE id_huesped = :NEW.id_huesped;
    END IF;

    -- DELETE
    IF DELETING THEN
        UPDATE total_consumos
        SET monto_consumos = monto_consumos - :OLD.monto
        WHERE id_huesped = :OLD.id_huesped;
    END IF;
END;
/

/* =====================================================
   BLOQUE DE PRUEBA CASO 1
===================================================== */

BEGIN
    INSERT INTO consumo
    VALUES ((SELECT MAX(id_consumo)+1 FROM consumo),
            1587,
            340006,
            150);

    DELETE FROM consumo
    WHERE id_consumo = 11473;

    UPDATE consumo
    SET monto = 95
    WHERE id_consumo = 10688;

    COMMIT;
END;
/

/* =====================================================
   CASO 2 – PACKAGE TOURS
===================================================== */


CREATE OR REPLACE PACKAGE pkg_tours AS
    FUNCTION fn_total_tours(p_id_huesped NUMBER) RETURN NUMBER;
END pkg_tours;
/

CREATE OR REPLACE PACKAGE BODY pkg_tours AS

    FUNCTION fn_total_tours(p_id_huesped NUMBER) RETURN NUMBER IS
        v_total NUMBER := 0;
    BEGIN
        SELECT NVL(SUM(t.valor_tour),0)
        INTO v_total
        FROM huesped_tour ht
        JOIN tour t ON ht.id_tour = t.id_tour
        WHERE ht.id_huesped = p_id_huesped;

        RETURN v_total;

    EXCEPTION
        WHEN OTHERS THEN
            RETURN 0;
    END;

END pkg_tours;
/


CREATE OR REPLACE FUNCTION fn_consumos(p_id_huesped NUMBER)
RETURN NUMBER IS
    v_total NUMBER := 0;
BEGIN
    SELECT NVL(SUM(monto),0)
    INTO v_total
    FROM consumo
    WHERE id_huesped = p_id_huesped;

    RETURN v_total;

EXCEPTION
    WHEN OTHERS THEN
        RETURN 0;
END;
/


CREATE OR REPLACE FUNCTION fn_agencia(p_id_huesped NUMBER)
RETURN VARCHAR2 IS
    v_nombre VARCHAR2(50);
BEGIN
    SELECT NVL(a.nom_agencia,'NO REGISTRA AGENCIA')
    INTO v_nombre
    FROM huesped h
    LEFT JOIN agencia a
        ON h.id_agencia = a.id_agencia
    WHERE h.id_huesped = p_id_huesped;

    RETURN v_nombre;

EXCEPTION
    WHEN OTHERS THEN
        RETURN 'NO REGISTRA AGENCIA';
END;
/


CREATE OR REPLACE PROCEDURE pr_calculo IS

    CURSOR c_datos IS
        SELECT h.id_huesped,
               h.nom_huesped,
               r.id_reserva,
               r.estadia
        FROM huesped h
        JOIN reserva r 
            ON h.id_huesped = r.id_huesped;

    v_consumos NUMBER;
    v_tours NUMBER;
    v_agencia VARCHAR2(50);

    v_alojamiento NUMBER;
    v_subtotal NUMBER;
    v_desc_agencia NUMBER;
    v_total NUMBER;

BEGIN


    EXECUTE IMMEDIATE 'TRUNCATE TABLE detalle_diario_huespedes';
    EXECUTE IMMEDIATE 'TRUNCATE TABLE reg_errores';

    FOR rec IN c_datos LOOP

        BEGIN
        
            SELECT NVL(SUM(hb.valor_habitacion * rec.estadia),0)
            INTO v_alojamiento
            FROM detalle_reserva dr
            JOIN habitacion hb
                ON dr.id_habitacion = hb.id_habitacion
            WHERE dr.id_reserva = rec.id_reserva;

        
            v_consumos := fn_consumos(rec.id_huesped);

     
            v_tours := pkg_tours.fn_total_tours(rec.id_huesped);

        
            v_agencia := fn_agencia(rec.id_huesped);

     
            v_subtotal := v_alojamiento + v_consumos + v_tours;

         
            IF UPPER(v_agencia) = 'VIAJES ALBERTI' THEN
                v_desc_agencia := v_subtotal * 0.12;
            ELSE
                v_desc_agencia := 0;
            END IF;

   
            v_total := v_subtotal - v_desc_agencia;

         
            INSERT INTO detalle_diario_huespedes (
                id_huesped,
                nombre,
                agencia,
                alojamiento,
                consumos,
                tours,
                subtotal_pago,
                descuento_consumos,
                descuentos_agencia,
                total
            ) VALUES (
                rec.id_huesped,
                rec.nom_huesped,
                NVL(v_agencia,'NO REGISTRA AGENCIA'),
                ROUND(v_alojamiento * 915),
                ROUND(v_consumos * 915),
                ROUND(v_tours * 915),
                ROUND(v_subtotal * 915),
                0,
                ROUND(v_desc_agencia * 915),
                ROUND(v_total * 915)
            );

        EXCEPTION
            WHEN OTHERS THEN
                INSERT INTO reg_errores VALUES (
                    rec.id_huesped,
                    SQLERRM
                );
        END;

    END LOOP;

    COMMIT;

END;
/


BEGIN
    pr_calculo;
END;
/
