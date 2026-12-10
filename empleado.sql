-- =====================================================
-- NEXORA ERP - MODULO DE CAPITAL HUMANO
-- =====================================================
-- Requisitos:
-- 1. Base de datos creada mediante crearbd_mini_erp.sql.
-- 2. Procedimientos y vistas originales instalados.
--
-- Ejecutar este archivo despues de las definiciones
-- contenidas en srcipt erp panaderia.sql.
--
-- Actualiza:
-- spValidarAcceso
-- vwRptAsistencias
--
-- Agrega procedimientos y vistas de Capital Humano.
-- No elimina tablas ni registros existentes.
-- =====================================================

USE erp_panaderia;

-- 1. VISTA DE EMPLEADOS

CREATE OR REPLACE VIEW vwRptEmpleados AS
SELECT
    e.idEmpleado,
    e.nombreEmpleado,
    e.apellidoPaterno,
    e.apellidoMaterno,

    CONCAT_WS(' ',
        e.nombreEmpleado,
        e.apellidoPaterno,
        e.apellidoMaterno
    ) AS nombreCompleto,

    e.correoEmpleado,
    e.telefonoEmpleado,
    e.fechaContratacion,
    e.salario,
    e.estado,

    p.idPuesto,
    p.nombrePuesto,

    t.idTurno,
    t.nombreTurno,
    t.horaInicio,
    t.horaFin,
    t.toleranciaMinutos

FROM empleados AS e

INNER JOIN puestos AS p
    ON e.puestos_idPuesto = p.idPuesto

INNER JOIN turnos AS t
    ON e.turnos_idTurno = t.idTurno;

-- 2. VISTA DE PUESTOS

CREATE OR REPLACE VIEW vwRptPuestos AS
SELECT
    idPuesto,
    nombrePuesto,
    descripcionFunciones
FROM puestos;

-- 3. VISTA DE TURNOS

CREATE OR REPLACE VIEW vwRptTurnos AS
SELECT
    idTurno,
    nombreTurno,
    horaInicio,
    horaFin,
    toleranciaMinutos,

    CONCAT(
        TIME_FORMAT(horaInicio, '%H:%i'),
        ' - ',
        TIME_FORMAT(horaFin, '%H:%i')
    ) AS horario

FROM turnos;

-- 4. VISTA DE ASISTENCIAS
CREATE OR REPLACE VIEW vwRptAsistencias AS
SELECT
    a.idAsistencia,
    e.idEmpleado,

    CONCAT_WS(' ',
        e.nombreEmpleado,
        e.apellidoPaterno,
        e.apellidoMaterno
    ) AS nombreCompleto,

    p.nombrePuesto AS puesto,
    t.nombreTurno AS turno,

    DATE(a.horaEntrada) AS fecha,
    TIME(a.horaEntrada) AS horaEntrada,
    TIME(a.horaSalida) AS horaSalida,

    a.minutosRetardo,
    a.horasTrabajadas,
    a.estadoAsistencia,
    a.observaciones

FROM asistencias AS a

INNER JOIN empleados AS e
    ON a.empleados_idEmpleado = e.idEmpleado

INNER JOIN puestos AS p
    ON e.puestos_idPuesto = p.idPuesto

INNER JOIN turnos AS t
    ON e.turnos_idTurno = t.idTurno;


-- 5. PROCEDIMIENTO: BUSCAR EMPLEADOS

DROP PROCEDURE IF EXISTS spBuscarEmpleado;

DELIMITER $$

CREATE PROCEDURE spBuscarEmpleado(
    IN pBusqueda VARCHAR(150)
)
BEGIN

    SELECT *
    FROM vwRptEmpleados
    WHERE
        COALESCE(TRIM(pBusqueda), '') = ''
        OR nombreCompleto LIKE CONCAT('%', TRIM(pBusqueda), '%')
        OR correoEmpleado LIKE CONCAT('%', TRIM(pBusqueda), '%')
        OR nombrePuesto LIKE CONCAT('%', TRIM(pBusqueda), '%')
        OR CAST(idEmpleado AS CHAR) = TRIM(pBusqueda)

    ORDER BY nombreCompleto ASC;

END $$

DELIMITER ;

-- 6. PROCEDIMIENTO: OBTENER EMPLEADO POR ID

DROP PROCEDURE IF EXISTS spObtenerEmpleado;

DELIMITER $$

CREATE PROCEDURE spObtenerEmpleado(
    IN pIdEmpleado INT
)
BEGIN

    SELECT *
    FROM vwRptEmpleados
    WHERE idEmpleado = pIdEmpleado;

END $$

DELIMITER ;

-- 7. PROCEDIMIENTO: REGISTRAR EMPLEADO

DROP PROCEDURE IF EXISTS spInsertarEmpleado;

DELIMITER $$

CREATE PROCEDURE spInsertarEmpleado(
    IN p_nombreEmpleado VARCHAR(45),
    IN p_apellidoPaterno VARCHAR(45),
    IN p_apellidoMaterno VARCHAR(45),
    IN p_correoEmpleado VARCHAR(45),
    IN p_contrasena VARCHAR(255),
    IN p_telefonoEmpleado VARCHAR(10),
    IN p_fechaContratacion DATE,
    IN p_salario DECIMAL(10,2),
    IN p_idPuesto INT,
    IN p_idTurno INT
)
BEGIN

    DECLARE v_idEmpleado INT;

    -- 1. Validar campos obligatorios

    IF IFNULL(TRIM(p_nombreEmpleado), '') = ''
        OR IFNULL(TRIM(p_apellidoPaterno), '') = ''
        OR IFNULL(TRIM(p_correoEmpleado), '') = ''
        OR IFNULL(TRIM(p_contrasena), '') = ''
        OR p_fechaContratacion IS NULL
        OR p_salario IS NULL
        OR p_idPuesto IS NULL
        OR p_idTurno IS NULL THEN

        SELECT
            '0' AS ban,
            'Completa los campos obligatorios.' AS msg;

    -- 2. Validar correo electrónico

    ELSEIF TRIM(p_correoEmpleado) NOT REGEXP
        '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$' THEN

        SELECT
            '0' AS ban,
            'El correo electrónico no es válido.' AS msg;

    -- 3. Verificar correo duplicado

    ELSEIF EXISTS (
        SELECT 1
        FROM empleados
        WHERE correoEmpleado = TRIM(p_correoEmpleado)
    ) THEN

        SELECT
            '0' AS ban,
            'El correo electrónico ya está registrado.' AS msg;

    -- 4. Validar contraseña

    ELSEIF CHAR_LENGTH(p_contrasena) < 8
        OR CHAR_LENGTH(p_contrasena) > 45 THEN

        SELECT
            '0' AS ban,
            'La contraseña debe contener entre 8 y 45 caracteres.' AS msg;

    -- 5. Validar teléfono

    ELSEIF IFNULL(p_telefonoEmpleado, '')
        NOT REGEXP '^[0-9]{10}$' THEN

        SELECT
            '0' AS ban,
            'El teléfono debe contener 10 dígitos.' AS msg;

    -- 6. Validar salario

    ELSEIF p_salario <= 0 THEN

        SELECT
            '0' AS ban,
            'El salario debe ser mayor a cero.' AS msg;

    -- 7. Validar puesto

    ELSEIF NOT EXISTS (
        SELECT 1
        FROM puestos
        WHERE idPuesto = p_idPuesto
    ) THEN

        SELECT
            '0' AS ban,
            'El puesto seleccionado no existe.' AS msg;

    -- 8. Validar turno

    ELSEIF NOT EXISTS (
        SELECT 1
        FROM turnos
        WHERE idTurno = p_idTurno
    ) THEN

        SELECT
            '0' AS ban,
            'El turno seleccionado no existe.' AS msg;

    ELSE

        -- 9. Registrar empleado

        INSERT INTO empleados (
            nombreEmpleado,
            apellidoPaterno,
            apellidoMaterno,
            correoEmpleado,
            contrasena,
            telefonoEmpleado,
            fechaContratacion,
            salario,
            estado,
            puestos_idPuesto,
            turnos_idTurno
        )
        VALUES (
            TRIM(p_nombreEmpleado),
            TRIM(p_apellidoPaterno),
            TRIM(p_apellidoMaterno),
            TRIM(p_correoEmpleado),
            p_contrasena,
            p_telefonoEmpleado,
            p_fechaContratacion,
            p_salario,
            'ACTIVO',
            p_idPuesto,
            p_idTurno
        );

        SET v_idEmpleado = LAST_INSERT_ID();

        -- 10. Devolver respuesta

        SELECT
            '1' AS ban,
            'Empleado registrado correctamente.' AS msg,
            v_idEmpleado AS idEmpleado;

    END IF;

END $$

DELIMITER ;

-- 8. PROCEDIMIENTO: ACTUALIZAR EMPLEADO

DROP PROCEDURE IF EXISTS spActualizarEmpleado;

DELIMITER $$

CREATE PROCEDURE spActualizarEmpleado(
    IN p_idEmpleado INT,
    IN p_nombreEmpleado VARCHAR(45),
    IN p_apellidoPaterno VARCHAR(45),
    IN p_apellidoMaterno VARCHAR(45),
    IN p_correoEmpleado VARCHAR(45),
    IN p_telefonoEmpleado VARCHAR(10),
    IN p_fechaContratacion DATE,
    IN p_salario DECIMAL(10,2),
    IN p_idPuesto INT,
    IN p_idTurno INT
)
BEGIN

    -- 1. Validar existencia del empleado

    IF NOT EXISTS (
        SELECT 1
        FROM empleados
        WHERE idEmpleado = p_idEmpleado
    ) THEN

        SELECT
            '0' AS ban,
            'El empleado no existe.' AS msg;

    -- 2. Validar que el ID identifique un solo empleado

    ELSEIF (
        SELECT COUNT(*)
        FROM empleados
        WHERE idEmpleado = p_idEmpleado
    ) > 1 THEN

        SELECT
            '0' AS ban,
            'El identificador del empleado es ambiguo.' AS msg;

    -- 3. Validar campos obligatorios

    ELSEIF IFNULL(TRIM(p_nombreEmpleado), '') = ''
        OR IFNULL(TRIM(p_apellidoPaterno), '') = ''
        OR IFNULL(TRIM(p_correoEmpleado), '') = ''
        OR p_fechaContratacion IS NULL
        OR p_salario IS NULL
        OR p_idPuesto IS NULL
        OR p_idTurno IS NULL THEN

        SELECT
            '0' AS ban,
            'Completa los campos obligatorios.' AS msg;

    -- 4. Validar correo electrónico

    ELSEIF TRIM(p_correoEmpleado) NOT REGEXP
        '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$' THEN

        SELECT
            '0' AS ban,
            'El correo electrónico no es válido.' AS msg;

    -- 5. Validar correo duplicado

    ELSEIF EXISTS (
        SELECT 1
        FROM empleados
        WHERE correoEmpleado = TRIM(p_correoEmpleado)
        AND idEmpleado <> p_idEmpleado
    ) THEN

        SELECT
            '0' AS ban,
            'El correo electrónico pertenece a otro empleado.' AS msg;

    -- 6. Validar teléfono

    ELSEIF IFNULL(p_telefonoEmpleado, '')
        NOT REGEXP '^[0-9]{10}$' THEN

        SELECT
            '0' AS ban,
            'El teléfono debe contener 10 dígitos.' AS msg;

    -- 7. Validar salario

    ELSEIF p_salario <= 0 THEN

        SELECT
            '0' AS ban,
            'El salario debe ser mayor a cero.' AS msg;

    -- 8. Validar puesto

    ELSEIF NOT EXISTS (
        SELECT 1
        FROM puestos
        WHERE idPuesto = p_idPuesto
    ) THEN

        SELECT
            '0' AS ban,
            'El puesto seleccionado no existe.' AS msg;

    -- 9. Validar turno

    ELSEIF NOT EXISTS (
        SELECT 1
        FROM turnos
        WHERE idTurno = p_idTurno
    ) THEN

        SELECT
            '0' AS ban,
            'El turno seleccionado no existe.' AS msg;

    ELSE

        -- 10. Actualizar datos del empleado

        UPDATE empleados
        SET
            nombreEmpleado = TRIM(p_nombreEmpleado),
            apellidoPaterno = TRIM(p_apellidoPaterno),
            apellidoMaterno = TRIM(p_apellidoMaterno),
            correoEmpleado = TRIM(p_correoEmpleado),
            telefonoEmpleado = p_telefonoEmpleado,
            fechaContratacion = p_fechaContratacion,
            salario = p_salario,
            puestos_idPuesto = p_idPuesto,
            turnos_idTurno = p_idTurno

        WHERE idEmpleado = p_idEmpleado;

        -- 11. Devolver respuesta

        SELECT
            '1' AS ban,
            'Empleado actualizado correctamente.' AS msg,
            p_idEmpleado AS idEmpleado;

    END IF;

END $$

DELIMITER ;

-- 9. PROCEDIMIENTO: BAJA LOGICA DE EMPLEADO

DROP PROCEDURE IF EXISTS spBajaEmpleado;

DELIMITER $$

CREATE PROCEDURE spBajaEmpleado(
    IN p_idEmpleado INT
)
BEGIN

    -- 1. Validar existencia del empleado

    IF NOT EXISTS (
        SELECT 1
        FROM empleados
        WHERE idEmpleado = p_idEmpleado
    ) THEN

        SELECT
            '0' AS ban,
            'El empleado no existe.' AS msg;

    -- 2. Validar que el ID identifique un solo empleado

    ELSEIF (
        SELECT COUNT(*)
        FROM empleados
        WHERE idEmpleado = p_idEmpleado
    ) > 1 THEN

        SELECT
            '0' AS ban,
            'El identificador del empleado es ambiguo.' AS msg;

    -- 3. Verificar si el empleado ya fue dado de baja

    ELSEIF EXISTS (
        SELECT 1
        FROM empleados
        WHERE idEmpleado = p_idEmpleado
        AND estado IN ('INACTIVO', 'BAJA')
    ) THEN

        SELECT
            '0' AS ban,
            'El empleado ya se encuentra dado de baja.' AS msg;

    -- 4. Impedir la baja de administradores

    ELSEIF EXISTS (
        SELECT 1
        FROM empleados AS e
        INNER JOIN puestos AS p
            ON e.puestos_idPuesto = p.idPuesto
        WHERE e.idEmpleado = p_idEmpleado
        AND p.nombrePuesto = 'Administrador'
    ) THEN

        SELECT
            '0' AS ban,
            'No se puede dar de baja a un administrador.' AS msg;

    ELSE

        -- 5. Realizar baja lógica

        UPDATE empleados
        SET estado = 'INACTIVO'
        WHERE idEmpleado = p_idEmpleado;

        -- 6. Devolver respuesta

        SELECT
            '1' AS ban,
            'Empleado dado de baja correctamente.' AS msg,
            p_idEmpleado AS idEmpleado;

    END IF;

END $$

DELIMITER ;

-- 10. PROCEDIMIENTO: VALIDAR ACCESO

DROP PROCEDURE IF EXISTS spValidarAcceso;

DELIMITER $$

CREATE PROCEDURE spValidarAcceso(
    IN p_correo VARCHAR(45),
    IN p_contrasena VARCHAR(255)
)
BEGIN

    DECLARE v_idEmpleado INT;
    DECLARE v_nombreCompleto VARCHAR(150);
    DECLARE v_correoEmpleado VARCHAR(45);
    DECLARE v_estado VARCHAR(45);
    DECLARE v_idPuesto INT;
    DECLARE v_rol VARCHAR(45);
    DECLARE v_idTurno INT;
    DECLARE v_nombreTurno VARCHAR(45);
    DECLARE v_horaInicio TIME;
    DECLARE v_horaFin TIME;
    DECLARE v_tolerancia INT;
    DECLARE v_horaInicioPermitida TIME;
    DECLARE v_horaActual TIME;
    DECLARE v_enHorario BOOLEAN DEFAULT FALSE;

    -- 1. Buscar al empleado con sus datos de puesto y turno

    SELECT
        e.idEmpleado,

        CONCAT_WS(' ',
            e.nombreEmpleado,
            e.apellidoPaterno,
            e.apellidoMaterno
        ),

        e.correoEmpleado,
        e.estado,
        p.idPuesto,
        p.nombrePuesto,
        t.idTurno,
        t.nombreTurno,
        t.horaInicio,
        t.horaFin,
        IFNULL(t.toleranciaMinutos, 0)

    INTO
        v_idEmpleado,
        v_nombreCompleto,
        v_correoEmpleado,
        v_estado,
        v_idPuesto,
        v_rol,
        v_idTurno,
        v_nombreTurno,
        v_horaInicio,
        v_horaFin,
        v_tolerancia

    FROM empleados AS e

    INNER JOIN puestos AS p
        ON e.puestos_idPuesto = p.idPuesto

    INNER JOIN turnos AS t
        ON e.turnos_idTurno = t.idTurno

    WHERE e.correoEmpleado = TRIM(p_correo)
        AND e.contrasena = p_contrasena

    LIMIT 1;

    -- 2. Validar correo y contraseña

    IF v_idEmpleado IS NULL THEN

        SELECT
            '0' AS ban,
            'Correo o contraseña incorrectos.' AS msg;

    -- 3. Validar estado del empleado

    ELSEIF IFNULL(v_estado, '') <> 'ACTIVO' THEN

        SELECT
            '0' AS ban,
            'Tu usuario se encuentra dado de baja. Contacta al Administrador.' AS msg;

    ELSE

        -- 4. Obtener hora actual y calcular tolerancia

        SET v_horaActual = CURTIME();

        SET v_horaInicioPermitida = SUBTIME(
            v_horaInicio,
            SEC_TO_TIME(v_tolerancia * 60)
        );

        -- 5. Validar horario del turno

        IF v_horaInicioPermitida <= v_horaFin THEN

            -- Turno normal: matutino o vespertino

            IF v_horaActual >= v_horaInicioPermitida
                AND v_horaActual <= v_horaFin THEN

                SET v_enHorario = TRUE;

            END IF;

        ELSE

            -- Turno nocturno: cruza la medianoche

            IF v_horaActual >= v_horaInicioPermitida
                OR v_horaActual <= v_horaFin THEN

                SET v_enHorario = TRUE;

            END IF;

        END IF;

        -- 6. Validar acceso según el rol y horario

        IF v_rol = 'Administrador'
            OR v_enHorario = TRUE THEN

            SELECT
                '1' AS ban,
                'Acceso concedido.' AS msg,
                v_idEmpleado AS idEmpleado,
                v_nombreCompleto AS nombreCompleto,
                v_correoEmpleado AS correoEmpleado,
                v_idPuesto AS idPuesto,
                v_rol AS rol,
                v_idTurno AS idTurno,
                v_nombreTurno AS nombreTurno;

        ELSE

            -- 7. Denegar acceso fuera del horario

            SELECT
                '0' AS ban,

                CONCAT(
                    'Acceso denegado: estás fuera de tu turno ',
                    v_nombreTurno,
                    ' (',
                    TIME_FORMAT(v_horaInicio, '%H:%i'),
                    ' - ',
                    TIME_FORMAT(v_horaFin, '%H:%i'),
                    ').'
                ) AS msg;

        END IF;

    END IF;

END $$

DELIMITER ;