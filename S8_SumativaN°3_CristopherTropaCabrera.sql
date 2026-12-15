/* ******************************************************************************************************************************************************************************
   EVALUACIÓN SUMATIVA SEMANA 8 - DBMS COLLEGE
   Nombre : Cristopher Tropa Cabrera
   
   Orden de ejecución (cada bloque con SU conexión, usando F5):
     1) ADMIN / SYS   : usuarios, roles y privilegios de sistema.
     2) PRY2205_USER1 : script de creación y poblado, sinónimos y privilegios.
     3) PRY2205_USER2 : Caso 2 (informe de detalle).
     4) PRY2205_USER1 : Caso 3.1 (vista) y Caso 3.2 (índices).
*/


/* ******************************************************************************************************************************************************************************
   USUARIO: ADMIN (Oracle Cloud) o SYS / SYSTEM (Oracle XE)
   CASO 1: ESTRATEGIA DE SEGURIDAD
*/

-- Solo Oracle XE: trabajar en la base conectable. En Oracle Cloud, omitir.
ALTER SESSION SET CONTAINER = XEPDB1;

/* Limpieza (solo si necesita repetir TODO desde cero; borra los objetos).
DROP USER PRY2205_USER2 CASCADE;
DROP USER PRY2205_USER1 CASCADE;
DROP ROLE PRY2205_ROL_D;
DROP ROLE PRY2205_ROL_P;
DROP PUBLIC SYNONYM SYN_PRESTAMO;
DROP PUBLIC SYNONYM SYN_LIBRO;
DROP PUBLIC SYNONYM SYN_ALUMNO;
DROP PUBLIC SYNONYM SYN_CARRERA;
DROP PUBLIC SYNONYM SYN_REBAJA_MULTA;
DROP PUBLIC SYNONYM SYN_VALOR_MULTA;
DROP PUBLIC SYNONYM SYN_DET_PRESTAMO;
*/

-- Usuarios (en Oracle Cloud, reemplazar USERS por DATA).
CREATE USER PRY2205_USER1
    IDENTIFIED BY "PRY2205.semana_8"
    DEFAULT TABLESPACE USERS
    TEMPORARY TABLESPACE TEMP
    QUOTA 100M ON USERS;

CREATE USER PRY2205_USER2
    IDENTIFIED BY "PRY2205.semana_8"
    DEFAULT TABLESPACE USERS
    TEMPORARY TABLESPACE TEMP
    QUOTA 10M ON USERS;

-- Roles.
CREATE ROLE PRY2205_ROL_D;   -- Dueño del modelo (USER1).
CREATE ROLE PRY2205_ROL_P;   -- Desarrollador (USER2).

-- Privilegios de sistema agrupados en roles (menor privilegio).
-- Crear índices sobre tablas propias no requiere un privilegio adicional.
GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW,
      CREATE SYNONYM, CREATE PUBLIC SYNONYM
   TO PRY2205_ROL_D;

GRANT CREATE SESSION, CREATE SEQUENCE, CREATE PROCEDURE, CREATE ROLE
   TO PRY2205_ROL_P;

GRANT PRY2205_ROL_D TO PRY2205_USER1;
GRANT PRY2205_ROL_P TO PRY2205_USER2;


/* ******************************************************************************************************************************************************************************
   USUARIO: PRY2205_USER1
   CASO 1: SINÓNIMOS Y PRIVILEGIOS DE OBJETO
   * ANTES de este bloque, ejecutar con PRY2205_USER1 el script PRY2205_Exp3_S8_CreaEsquemaPoblado (forma B).sql.
    */

-- Ejecutar ANTES del script de poblado, en la misma conexión.
ALTER SESSION SET NLS_DATE_FORMAT = 'DD/MM/YYYY';

-- Sinónimos PÚBLICOS: objetos que usa otro usuario (USER2).
CREATE PUBLIC SYNONYM SYN_PRESTAMO     FOR PRY2205_USER1.PRESTAMO;
CREATE PUBLIC SYNONYM SYN_LIBRO        FOR PRY2205_USER1.LIBRO;
CREATE PUBLIC SYNONYM SYN_ALUMNO       FOR PRY2205_USER1.ALUMNO;
CREATE PUBLIC SYNONYM SYN_CARRERA      FOR PRY2205_USER1.CARRERA;
CREATE PUBLIC SYNONYM SYN_REBAJA_MULTA FOR PRY2205_USER1.REBAJA_MULTA;
CREATE PUBLIC SYNONYM SYN_VALOR_MULTA  FOR PRY2205_USER1.VALOR_MULTA_PRESTAMO;
CREATE PUBLIC SYNONYM SYN_DET_PRESTAMO FOR PRY2205_USER1.DETALLE_PRESTAMO_MENSUAL;

-- Sinónimos PRIVADOS: uso exclusivo del dueño en el Caso 3.
CREATE OR REPLACE SYNONYM PRV_DETALLE  FOR DETALLE_PRESTAMO_MENSUAL;
CREATE OR REPLACE SYNONYM PRV_PRESTAMO FOR PRESTAMO;
CREATE OR REPLACE SYNONYM PRV_ALUMNO   FOR ALUMNO;
CREATE OR REPLACE SYNONYM PRV_CARRERA  FOR CARRERA;

-- Privilegios de objeto: solo las tablas estrictamente necesarias.
GRANT SELECT ON PRESTAMO             TO PRY2205_ROL_P;
GRANT SELECT ON LIBRO                TO PRY2205_ROL_P;
GRANT SELECT ON ALUMNO               TO PRY2205_ROL_P;
GRANT SELECT ON CARRERA              TO PRY2205_ROL_P;
GRANT SELECT ON REBAJA_MULTA         TO PRY2205_ROL_P;
GRANT SELECT ON VALOR_MULTA_PRESTAMO TO PRY2205_ROL_P;
GRANT SELECT, INSERT ON DETALLE_PRESTAMO_MENSUAL TO PRY2205_ROL_P;


/* ******************************************************************************************************************************************************************************
   USUARIO: PRY2205_USER2   (conectarse DESPUÉS de los GRANT anteriores)
   CASO 2: INFORME DETALLE MENSUAL DE PRÉSTAMOS
   
   Reglas:
   - Fecha de proceso: mes y año de ejecución (MM/YYYY).
   - Préstamos iniciados el mismo mes del año anterior.
   - Atraso: fecha de entrega - fecha de término (mínimo 0). Si no hay entrega, se calcula hasta hoy.
   - VALOR_MULTA_PRESTAMO tiene el día 3 en dos tramos: se aplica el menor valor para no duplicar el préstamo. El día 6 no tiene tramo: multa 0. No se modifican los parámetros originales.
    */

CREATE SEQUENCE SEQ_DET_PRESTAMO_MENSUAL
    START WITH 1
    INCREMENT BY 1
    NOCACHE;

INSERT INTO SYN_DET_PRESTAMO (
    correlativo, fecha_proceso, prestamoid, libro, ejemplarid,
    alumno, carrera, dias_atraso_devolucion, valor_multa
)
SELECT
    SEQ_DET_PRESTAMO_MENSUAL.NEXTVAL         AS CORRELATIVO,
    TO_CHAR(SYSDATE, 'MM/YYYY')              AS FECHA_PROCESO,
    t.prestamoid                             AS PRESTAMOID,
    t.libro                                  AS LIBRO,
    t.ejemplarid                             AS EJEMPLARID,
    t.alumno                                 AS ALUMNO,
    t.carrera                                AS CARRERA,
    t.dias_atraso                            AS DIAS_ATRASO_DEVOLUCION,
    ROUND(
        NVL((SELECT MIN(v.valor_multa)
               FROM SYN_VALOR_MULTA v
              WHERE LEAST(t.dias_atraso,
                          (SELECT MAX(cant_dias_ter) FROM SYN_VALOR_MULTA))
                    BETWEEN v.cant_dias_ini AND v.cant_dias_ter), 0)
        * (1 - NVL(t.porc_rebaja, 0) / 100)
    )                                        AS VALOR_MULTA
FROM (
    SELECT
        p.prestamoid,
        l.nombre_libro                       AS libro,
        p.ejemplarid                         AS ejemplarid,
        INITCAP(a.nombre || ' ' || a.apaterno || ' ' || a.amaterno) AS alumno,
        c.descripcion                        AS carrera,
        GREATEST(NVL(TRUNC(p.fecha_entrega), TRUNC(SYSDATE))
                 - TRUNC(p.fecha_termino), 0) AS dias_atraso,
        r.porc_rebaja_multa                  AS porc_rebaja
    FROM SYN_PRESTAMO p
    JOIN SYN_LIBRO   l ON l.libroid   = p.libroid
    JOIN SYN_ALUMNO  a ON a.alumnoid  = p.alumnoid
    JOIN SYN_CARRERA c ON c.carreraid = a.carreraid
    LEFT JOIN SYN_REBAJA_MULTA r ON r.carreraid = c.carreraid
    WHERE p.fecha_inicio >= ADD_MONTHS(TRUNC(SYSDATE, 'MM'), -12)
      AND p.fecha_inicio <  ADD_MONTHS(TRUNC(SYSDATE, 'MM'), -11)
      -- Evita duplicar el informe si se ejecuta dos veces en el mismo mes.
      AND NOT EXISTS (SELECT 1
                        FROM SYN_DET_PRESTAMO d
                       WHERE d.prestamoid    = p.prestamoid
                         AND d.fecha_proceso = TO_CHAR(SYSDATE, 'MM/YYYY'))
    ORDER BY p.fecha_inicio, p.prestamoid
) t;

COMMIT;

SELECT *
  FROM SYN_DET_PRESTAMO
 WHERE fecha_proceso = TO_CHAR(SYSDATE, 'MM/YYYY')
 ORDER BY correlativo;


/* ******************************************************************************************************************************************************************************
   USUARIO: PRY2205_USER1
   CASO 3.1: VISTA RESUMEN MENSUAL POR CARRERA (solo lectura)
*/

CREATE OR REPLACE VIEW VW_RESUMEN_PRESTAMO_MENSUAL AS
SELECT
    ROW_NUMBER() OVER (ORDER BY c.descripcion) AS CORRELATIVO,
    d.fecha_proceso                            AS FECHA_PROCESO,
    c.descripcion                              AS CARRERA,
    tot.total_alumnos                          AS TOTAL_ALUMNOS_CARRERA,
    COUNT(DISTINCT p.alumnoid)          AS TOTAL_ALUMNOS_SOLICITA_LIBRO,
    SUM(CASE WHEN d.dias_atraso_devolucion = 0 THEN 1 ELSE 0 END)
                                               AS TOTAL_DEVOL_EN_PLAZO,
    SUM(CASE WHEN d.dias_atraso_devolucion > 0 THEN 1 ELSE 0 END)
                                               AS TOTAL_DEVOL_FUERA_PLAZO,
    ROUND(SUM(NVL(d.valor_multa, 0)))          AS VALOR_TOTAL_MULTA
FROM PRV_DETALLE d
JOIN PRV_PRESTAMO p ON p.prestamoid = d.prestamoid
JOIN PRV_ALUMNO   a ON a.alumnoid   = p.alumnoid
JOIN PRV_CARRERA  c ON c.carreraid  = a.carreraid
JOIN (SELECT carreraid, COUNT(*) AS total_alumnos
        FROM PRV_ALUMNO
       GROUP BY carreraid) tot
  ON tot.carreraid = c.carreraid
WHERE d.fecha_proceso = TO_CHAR(SYSDATE, 'MM/YYYY')
GROUP BY d.fecha_proceso, c.carreraid, c.descripcion, tot.total_alumnos
ORDER BY c.descripcion
WITH READ ONLY;

SELECT * FROM VW_RESUMEN_PRESTAMO_MENSUAL ORDER BY carrera;


/* ******************************************************************************************************************************************************************************
   USUARIO: PRY2205_USER1
   CASO 3.2: PLAN DE EJECUCIÓN E ÍNDICES
*/

-- Actualiza las estadísticas (la tabla estaba vacía cuando se calcularon).
EXEC DBMS_STATS.GATHER_TABLE_STATS(USER, 'DETALLE_PRESTAMO_MENSUAL');

-- Plan ANTES de los índices (guardar captura).
EXPLAIN PLAN SET STATEMENT_ID = 'ANTES' FOR
SELECT * FROM VW_RESUMEN_PRESTAMO_MENSUAL ORDER BY carrera;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY('PLAN_TABLE', 'ANTES', 'TYPICAL'));

-- Filtro por FECHA_PROCESO (segunda columna de la PK, poco aprovechable).
-- Incluye las demás columnas que lee la vista: evita visitar la tabla.
CREATE INDEX IDX_DET_FECHA_PROCESO
    ON DETALLE_PRESTAMO_MENSUAL
       (fecha_proceso, prestamoid, dias_atraso_devolucion, valor_multa);

-- Join detalle -> préstamo -> alumno resuelto desde el índice.
CREATE INDEX IDX_PRESTAMO_ALUMNO
    ON PRESTAMO (prestamoid, alumnoid);

-- Conteo de alumnos por carrera.
CREATE INDEX IDX_ALUMNO_CARRERA
    ON ALUMNO (carreraid);

-- Plan DESPUÉS de los índices (comparar operaciones y costo).
EXPLAIN PLAN SET STATEMENT_ID = 'DESPUES' FOR
SELECT * FROM VW_RESUMEN_PRESTAMO_MENSUAL ORDER BY carrera;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY('PLAN_TABLE', 'DESPUES', 'TYPICAL'));

/* ******************************************************************************************************************************************************************************
   CONCLUSIONES DEL PLAN DE EJECUCIÓN (Oracle XE)
   ---------------------------------------------------------------------
   - El costo estimado de la vista bajó de 18 a 12.
   - DETALLE_PRESTAMO_MENSUAL: antes usaba INDEX SKIP SCAN sobre la PK y accedía a la tabla, ahora usa INDEX RANGE SCAN sobre IDX_DET_FECHA_PROCESO, sin visitar la tabla.
   - PRESTAMO: antes accedía a la tabla por ROWID, ahora usa INDEX FAST FULL SCAN sobre IDX_PRESTAMO_ALUMNO.
   - ALUMNO: antes tenía un TABLE ACCESS FULL; ahora se resuelve solo con índices (IDX_ALUMNO_CARRERA y ALUMNO_PK).
   - CARRERA mantiene el acceso por su PK, porque se necesita la descripción de la carrera.
*/
