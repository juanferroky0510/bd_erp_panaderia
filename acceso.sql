-- USE erp_panaderia;

DROP PROCEDURE IF EXISTS spValidarAcceso;
DELIMITER $$
CREATE PROCEDURE spValidarAcceso(
    IN p_correo VARCHAR(150),
    IN p_contrasena VARCHAR(255)
)
BEGIN
    IF EXISTS (
        SELECT 1
        FROM empleados
        WHERE correoEmpleado = p_correo
          AND contrasena = p_contrasena
          AND estado = 'ACTIVO'
    ) THEN
        SELECT
            '1' AS ban,
            'Acceso concedido.' AS msg,
            e.idEmpleado,
            CONCAT(e.nombreEmpleado, ' ', e.apellidoPaterno) AS nombre,
            e.correoEmpleado AS correo,
            'ADMINISTRADOR' AS rol
        FROM empleados e
        WHERE e.correoEmpleado = p_correo
          AND e.contrasena = p_contrasena
          AND e.estado = 'ACTIVO'
        ORDER BY e.idEmpleado ASC
        LIMIT 1;
    ELSE
        SELECT
            '0' AS ban,
            'Correo o contraseña incorrectos, o usuario inactivo.' AS msg;
    END IF;
END$$
DELIMITER ;