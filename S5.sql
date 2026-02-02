
-- CASO 1

DECLARE
  TYPE t_points IS VARRAY(4) OF NUMBER;
  v_points t_points := t_points(250, 300, 550, 700);

  TYPE r_det IS RECORD (
    numrun            NUMBER(10),
    dvrun             VARCHAR2(1),
    nro_tarjeta       NUMBER(30),
    nro_transaccion   NUMBER(10),
    fecha_transaccion DATE,
    tipo_transaccion  VARCHAR2(40),
    monto_transaccion NUMBER(10),
    puntos_allthebest NUMBER(10)
  );
  v_det r_det;

  c_trans SYS_REFCURSOR;

  CURSOR c_resumen_mes(p_mes_anno VARCHAR2) IS
    SELECT
      SUM(CASE WHEN tipo_transaccion = 'Compras Tiendas Retail o Asociadas' THEN monto_transaccion ELSE 0 END),
      SUM(CASE WHEN tipo_transaccion = 'Compras Tiendas Retail o Asociadas' THEN puntos_allthebest ELSE 0 END),
      SUM(CASE WHEN tipo_transaccion = 'Avance en Efectivo' THEN monto_transaccion ELSE 0 END),
      SUM(CASE WHEN tipo_transaccion = 'Avance en Efectivo' THEN puntos_allthebest ELSE 0 END),
      SUM(CASE WHEN tipo_transaccion = 'Súper Avance en Efectivo' THEN monto_transaccion ELSE 0 END),
      SUM(CASE WHEN tipo_transaccion = 'Súper Avance en Efectivo' THEN puntos_allthebest ELSE 0 END)
    FROM DETALLE_PUNTOS_TARJETA_CATB
    WHERE TO_CHAR(fecha_transaccion,'MMYYYY') = p_mes_anno;

  v_total_anual NUMBER;
  v_nombre_tipo_cliente VARCHAR2(30);

  v_base_pts NUMBER;
  v_extra_per_100k NUMBER;
  v_extra_pts NUMBER;
  v_total_pts NUMBER;

  v_mes_anno VARCHAR2(6);

  v_monto_total_compras     NUMBER;
  v_total_puntos_compras    NUMBER;
  v_monto_total_avances     NUMBER;
  v_total_puntos_avances    NUMBER;
  v_monto_total_savances    NUMBER;
  v_total_puntos_savances   NUMBER;

BEGIN
  EXECUTE IMMEDIATE 'TRUNCATE TABLE DETALLE_PUNTOS_TARJETA_CATB';
  EXECUTE IMMEDIATE 'TRUNCATE TABLE RESUMEN_PUNTOS_TARJETA_CATB';

  OPEN c_trans FOR
    SELECT
      c.numrun,
      c.dvrun,
      tc.nro_tarjeta,
      t.nro_transaccion,
      t.fecha_transaccion,
      SUBSTR(tt.nombre_tptran_tarjeta,1,40) AS tipo_transaccion,
      t.monto_transaccion,
      tcli.nombre_tipo_cliente,
      SUM(t.monto_transaccion) OVER (PARTITION BY c.numrun) AS total_anual
    FROM CLIENTE c
    JOIN TIPO_CLIENTE tcli
      ON tcli.cod_tipo_cliente = c.cod_tipo_cliente
    JOIN TARJETA_CLIENTE tc
      ON tc.numrun = c.numrun
    JOIN TRANSACCION_TARJETA_CLIENTE t
      ON t.nro_tarjeta = tc.nro_tarjeta
    JOIN TIPO_TRANSACCION_TARJETA tt
      ON tt.cod_tptran_tarjeta = t.cod_tptran_tarjeta
    WHERE EXTRACT(YEAR FROM t.fecha_transaccion) = :p_year_caso1
    ORDER BY t.fecha_transaccion, c.numrun, t.nro_transaccion;

  LOOP
    FETCH c_trans INTO
      v_det.numrun,
      v_det.dvrun,
      v_det.nro_tarjeta,
      v_det.nro_transaccion,
      v_det.fecha_transaccion,
      v_det.tipo_transaccion,
      v_det.monto_transaccion,
      v_nombre_tipo_cliente,
      v_total_anual;

    EXIT WHEN c_trans%NOTFOUND;

    v_base_pts := TRUNC(v_det.monto_transaccion / 100000) * v_points(1);

    v_extra_per_100k := 0;

    IF v_nombre_tipo_cliente IN ('Dueña(o) de Casa', 'Pensionados y Tercera Edad') THEN
      IF v_total_anual BETWEEN :p_tramo1_ini AND :p_tramo1_fin THEN
        v_extra_per_100k := v_points(2);
      ELSIF v_total_anual BETWEEN :p_tramo2_ini AND :p_tramo2_fin THEN
        v_extra_per_100k := v_points(3);
      ELSIF v_total_anual >= :p_tramo3_ini THEN
        v_extra_per_100k := v_points(4);
      ELSE
        v_extra_per_100k := 0;
      END IF;
    END IF;

    v_extra_pts := TRUNC(v_det.monto_transaccion / 100000) * v_extra_per_100k;
    v_total_pts := v_base_pts + v_extra_pts;

    v_det.puntos_allthebest := v_total_pts;

    INSERT INTO DETALLE_PUNTOS_TARJETA_CATB
      (numrun, dvrun, nro_tarjeta, nro_transaccion, fecha_transaccion, tipo_transaccion, monto_transaccion, puntos_allthebest)
    VALUES
      (v_det.numrun, v_det.dvrun, v_det.nro_tarjeta, v_det.nro_transaccion, v_det.fecha_transaccion, v_det.tipo_transaccion, v_det.monto_transaccion, v_det.puntos_allthebest);

  END LOOP;

  CLOSE c_trans;

  FOR m IN (
    SELECT DISTINCT TO_CHAR(fecha_transaccion,'MMYYYY') AS mes_anno
    FROM DETALLE_PUNTOS_TARJETA_CATB
    ORDER BY TO_CHAR(fecha_transaccion,'MMYYYY')
  ) LOOP
    v_mes_anno := m.mes_anno;

    OPEN c_resumen_mes(v_mes_anno);
    FETCH c_resumen_mes INTO
      v_monto_total_compras,
      v_total_puntos_compras,
      v_monto_total_avances,
      v_total_puntos_avances,
      v_monto_total_savances,
      v_total_puntos_savances;
    CLOSE c_resumen_mes;

    INSERT INTO RESUMEN_PUNTOS_TARJETA_CATB
      (mes_anno,
       monto_total_compras, total_puntos_compras,
       monto_total_avances, total_puntos_avances,
       monto_total_savances, total_puntos_savances)
    VALUES
      (v_mes_anno,
       NVL(v_monto_total_compras,0),  NVL(v_total_puntos_compras,0),
       NVL(v_monto_total_avances,0),  NVL(v_total_puntos_avances,0),
       NVL(v_monto_total_savances,0), NVL(v_total_puntos_savances,0));
  END LOOP;

  COMMIT;

EXCEPTION
  WHEN OTHERS THEN
    ROLLBACK;
    RAISE;
END;
/

-- CASO 2

DECLARE
  CURSOR c_combo IS
    SELECT DISTINCT
      TO_CHAR(t.fecha_transaccion,'MMYYYY') AS mes_anno,
      SUBSTR(tt.nombre_tptran_tarjeta,1,40) AS tipo_transaccion
    FROM TRANSACCION_TARJETA_CLIENTE t
    JOIN TIPO_TRANSACCION_TARJETA tt
      ON tt.cod_tptran_tarjeta = t.cod_tptran_tarjeta
    WHERE EXTRACT(YEAR FROM t.fecha_transaccion) = :p_year_caso2
      AND tt.nombre_tptran_tarjeta IN ('Avance en Efectivo', 'Súper Avance en Efectivo')
    ORDER BY TO_CHAR(t.fecha_transaccion,'MMYYYY'), SUBSTR(tt.nombre_tptran_tarjeta,1,40);

  CURSOR c_det(p_mes_anno VARCHAR2, p_tipo VARCHAR2) IS
    SELECT
      c.numrun,
      c.dvrun,
      tc.nro_tarjeta,
      t.nro_transaccion,
      t.fecha_transaccion,
      SUBSTR(tt.nombre_tptran_tarjeta,1,40) AS tipo_transaccion,
      t.monto_total_transaccion AS monto_total
    FROM CLIENTE c
    JOIN TARJETA_CLIENTE tc
      ON tc.numrun = c.numrun
    JOIN TRANSACCION_TARJETA_CLIENTE t
      ON t.nro_tarjeta = tc.nro_tarjeta
    JOIN TIPO_TRANSACCION_TARJETA tt
      ON tt.cod_tptran_tarjeta = t.cod_tptran_tarjeta
    WHERE EXTRACT(YEAR FROM t.fecha_transaccion) = :p_year_caso2
      AND tt.nombre_tptran_tarjeta IN ('Avance en Efectivo', 'Súper Avance en Efectivo')
      AND TO_CHAR(t.fecha_transaccion,'MMYYYY') = p_mes_anno
      AND SUBSTR(tt.nombre_tptran_tarjeta,1,40) = p_tipo
    ORDER BY t.fecha_transaccion, c.numrun;

  v_pct NUMBER;
  v_aporte NUMBER;

  v_monto_total_mes_tipo NUMBER;
  v_aporte_total_mes_tipo NUMBER;

BEGIN
  EXECUTE IMMEDIATE 'TRUNCATE TABLE DETALLE_APORTE_SBIF';
  EXECUTE IMMEDIATE 'TRUNCATE TABLE RESUMEN_APORTE_SBIF';

  FOR x IN c_combo LOOP
    v_monto_total_mes_tipo := 0;
    v_aporte_total_mes_tipo := 0;

    FOR r IN c_det(x.mes_anno, x.tipo_transaccion) LOOP
      BEGIN
        SELECT porc_aporte_sbif
        INTO v_pct
        FROM TRAMO_APORTE_SBIF
        WHERE r.monto_total BETWEEN tramo_inf_av_sav AND tramo_sup_av_sav;
      EXCEPTION
        WHEN NO_DATA_FOUND THEN
          v_pct := 0;
      END;

      v_aporte := ROUND(r.monto_total * (v_pct / 100));

      INSERT INTO DETALLE_APORTE_SBIF
        (numrun, dvrun, nro_tarjeta, nro_transaccion, fecha_transaccion, tipo_transaccion, monto_transaccion, aporte_sbif)
      VALUES
        (r.numrun, r.dvrun, r.nro_tarjeta, r.nro_transaccion, r.fecha_transaccion, r.tipo_transaccion, r.monto_total, v_aporte);

      v_monto_total_mes_tipo := v_monto_total_mes_tipo + r.monto_total;
      v_aporte_total_mes_tipo := v_aporte_total_mes_tipo + v_aporte;
    END LOOP;

    INSERT INTO RESUMEN_APORTE_SBIF
      (mes_anno, tipo_transaccion, monto_total_transacciones, aporte_total_abif)
    VALUES
      (x.mes_anno, x.tipo_transaccion, NVL(v_monto_total_mes_tipo,0), NVL(v_aporte_total_mes_tipo,0));
  END LOOP;

  COMMIT;

EXCEPTION
  WHEN OTHERS THEN
    ROLLBACK;
    RAISE;
END;
/

