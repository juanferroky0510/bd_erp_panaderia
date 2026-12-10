USE erp_panaderia;

-- =========================================================
-- 1. GESTIÓN DE RECETAS E INGREDIENTES
-- =========================================================
DROP PROCEDURE IF EXISTS spInsertarReceta;
DROP PROCEDURE IF EXISTS spGuardarDetalleReceta;

DELIMITER $$

CREATE PROCEDURE spInsertarReceta(
    IN p_idEmpleado INT,
    IN p_nombreReceta VARCHAR(100)
)
BEGIN
    INSERT INTO recetas (nombreReceta, estado)
    VALUES (p_nombreReceta, 'ACTIVO');

    SELECT
        '1' AS ban,
        LAST_INSERT_ID() AS idRecetas,
        'Receta registrada correctamente.' AS msg;
END$$

CREATE PROCEDURE spGuardarDetalleReceta(
    IN p_idEmpleado INT,
    IN p_idReceta INT,
    IN p_idProducto INT,
    IN p_cantidad DECIMAL(10,3)
)
BEGIN
    INSERT INTO detallesreceta (cantidadNecesaria, recetas_idRecetas, productos_idProducto)
    VALUES (p_cantidad, p_idReceta, p_idProducto);

    SELECT '1' AS ban, 'Ingrediente guardado.' AS msg;
END$$

DELIMITER ;

-- =========================================================
-- 2. CREACIÓN DE ORDEN DE PRODUCCIÓN CON DESCUENTO FEFO
-- =========================================================
DROP PROCEDURE IF EXISTS spCrearOrdenProduccion;

DELIMITER $$

CREATE PROCEDURE spCrearOrdenProduccion(
    IN p_idEmpleado INT,
    IN p_idRecetas INT,
    IN p_cantidadPlaneada DECIMAL(10,3)
)
BEGIN
    DECLARE v_idOrden INT;
    DECLARE v_insumoFaltante VARCHAR(100);
    DECLARE v_requeridoFaltante DECIMAL(10,3);
    DECLARE v_disponibleFaltante DECIMAL(10,3);

    DECLARE v_done_ing INT DEFAULT 0;
    DECLARE v_idProducto INT;
    DECLARE v_cantidadNecesaria DECIMAL(10,3);
    DECLARE v_restantePorDescontar DECIMAL(10,3);

    DECLARE v_idInventario INT;
    DECLARE v_stockLote DECIMAL(10,3);
    DECLARE v_costoLote DECIMAL(10,2);
    DECLARE v_descontar DECIMAL(10,3);

    DECLARE cur_ingredientes CURSOR FOR
        SELECT productos_idProducto, cantidadNecesaria
        FROM detallesreceta
        WHERE recetas_idRecetas = p_idRecetas;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done_ing = 1;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SELECT '0' AS ban, 'Error interno al validar o descontar el inventario de la orden.' AS msg;
    END;

    IF NOT EXISTS (SELECT 1 FROM recetas WHERE idRecetas = p_idRecetas) THEN
        SELECT '0' AS ban, 'La receta seleccionada no existe.' AS msg;

    ELSEIF p_cantidadPlaneada IS NULL OR p_cantidadPlaneada <= 0 THEN
        SELECT '0' AS ban, 'La cantidad planeada debe ser mayor a cero.' AS msg;

    ELSEIF NOT EXISTS (SELECT 1 FROM detallesreceta WHERE recetas_idRecetas = p_idRecetas) THEN
        SELECT '0' AS ban, 'Esta receta no tiene ingredientes asignados. Edítala para agregar insumos antes de producir.' AS msg;

    ELSE
        SELECT
            p.nombreProducto,
            ROUND(dr.cantidadNecesaria * p_cantidadPlaneada, 3),
            IFNULL(SUM(i.cantidadDisponible), 0)
        INTO
            v_insumoFaltante,
            v_requeridoFaltante,
            v_disponibleFaltante
        FROM detallesreceta dr
        INNER JOIN productos p ON p.idProducto = dr.productos_idProducto
        LEFT JOIN inventario i
            ON i.productos_idProducto = dr.productos_idProducto
            AND i.cantidadDisponible > 0
        WHERE dr.recetas_idRecetas = p_idRecetas
        GROUP BY dr.productos_idProducto, p.nombreProducto, dr.cantidadNecesaria
        HAVING IFNULL(SUM(i.cantidadDisponible), 0) < ROUND(dr.cantidadNecesaria * p_cantidadPlaneada, 3)
        LIMIT 1;

        IF v_insumoFaltante IS NOT NULL THEN
            SELECT
                '0' AS ban,
                CONCAT(
                    'Stock insuficiente de "', v_insumoFaltante,
                    '". Se requieren ', v_requeridoFaltante,
                    ' y solo hay ', v_disponibleFaltante, ' disponibles.'
                ) AS msg;
        ELSE
            START TRANSACTION;

            INSERT INTO ordenesproduccion (
                fechaProduccion,
                cantidadPlaneada,
                cantidadProducida,
                estado,
                recetas_idRecetas,
                empleados_idEmpleado
            )
            VALUES (
                NOW(),
                p_cantidadPlaneada,
                0,
                'EN PROCESO',
                p_idRecetas,
                p_idEmpleado
            );

            SET v_idOrden = LAST_INSERT_ID();

            OPEN cur_ingredientes;

            loop_ingredientes: LOOP
                FETCH cur_ingredientes INTO v_idProducto, v_cantidadNecesaria;
                IF v_done_ing = 1 THEN
                    LEAVE loop_ingredientes;
                END IF;

                SET v_restantePorDescontar = ROUND(v_cantidadNecesaria * p_cantidadPlaneada, 3);

                WHILE v_restantePorDescontar > 0 DO
                    SELECT idinventario, cantidadDisponible, IFNULL(costoUnitario, 0)
                    INTO v_idInventario, v_stockLote, v_costoLote
                    FROM inventario
                    WHERE productos_idProducto = v_idProducto
                      AND cantidadDisponible > 0
                    ORDER BY
                        CASE WHEN fechaCaducidad IS NULL THEN 1 ELSE 0 END ASC,
                        fechaCaducidad ASC,
                        idinventario ASC
                    LIMIT 1
                    FOR UPDATE;

                    IF v_stockLote >= v_restantePorDescontar THEN
                        SET v_descontar = v_restantePorDescontar;
                    ELSE
                        SET v_descontar = v_stockLote;
                    END IF;

                    UPDATE inventario
                    SET cantidadDisponible = ROUND(cantidadDisponible - v_descontar, 3)
                    WHERE idinventario = v_idInventario;

                    INSERT INTO movimientosinventario (
                        tipoMovimiento,
                        cantidad,
                        costoAplicado,
                        fechaActualizacion,
                        causaMerma,
                        empleados_idEmpleado,
                        inventario_idinventario
                    )
                    VALUES (
                        'SALIDA',
                        v_descontar,
                        ROUND(v_descontar * v_costoLote, 2),
                        NOW(),
                        CONCAT('Orden de produccion #', v_idOrden),
                        p_idEmpleado,
                        v_idInventario
                    );

                    SET v_restantePorDescontar = ROUND(v_restantePorDescontar - v_descontar, 3);
                END WHILE;
            END LOOP;

            CLOSE cur_ingredientes;

            COMMIT;

            SELECT
                '1' AS ban,
                'Orden de producción creada y stock descontado mediante FEFO.' AS msg,
                v_idOrden AS idOrdenProduccion;
        END IF;
    END IF;
END$$

DELIMITER ;

-- =========================================================
-- 3. CONSULTA Y ACTUALIZACIÓN DE RECETAS Y ÓRDENES
-- =========================================================
DROP PROCEDURE IF EXISTS spBuscarReceta;
DROP PROCEDURE IF EXISTS spBuscarOrdenProduccion;
DROP PROCEDURE IF EXISTS spActualizarOrdenProduccion;

DELIMITER $$

CREATE PROCEDURE spBuscarReceta(
    IN p_busqueda VARCHAR(100),
    IN p_estado VARCHAR(30),
    IN p_idProducto INT
)
BEGIN
    SELECT
        r.idRecetas,
        r.idRecetas AS idReceta,
        r.nombreReceta,
        r.estado
    FROM recetas r
    WHERE (p_busqueda = '' OR r.nombreReceta LIKE CONCAT('%', p_busqueda, '%'))
      AND (p_estado = 'TODOS' OR p_estado = '' OR r.estado = p_estado)
      AND (p_idProducto = 0 OR p_idProducto IS NULL);
END$$

CREATE PROCEDURE spBuscarOrdenProduccion(
    IN p_busqueda VARCHAR(100),
    IN p_estado VARCHAR(30),
    IN p_dias INT
)
BEGIN
    SELECT
        op.idOrdenProduccion,
        op.fechaProduccion,
        op.cantidadPlaneada,
        op.cantidadProducida,
        op.estado,
        op.recetas_idRecetas,
        op.empleados_idEmpleado,
        r.nombreReceta,
        CONCAT(e.nombreEmpleado, ' ', e.apellidoPaterno) AS responsable
    FROM ordenesproduccion op
    LEFT JOIN recetas r ON op.recetas_idRecetas = r.idRecetas
    LEFT JOIN empleados e ON op.empleados_idEmpleado = e.idEmpleado
    WHERE (p_busqueda = '' OR r.nombreReceta LIKE CONCAT('%', p_busqueda, '%')
           OR e.nombreEmpleado LIKE CONCAT('%', p_busqueda, '%'))
      AND (p_estado = 'TODOS' OR p_estado = '' OR op.estado = p_estado)
      AND (p_dias = 0 OR op.fechaProduccion >= DATE_SUB(CURDATE(), INTERVAL p_dias DAY))
    ORDER BY op.idOrdenProduccion DESC;
END$$

CREATE PROCEDURE spActualizarOrdenProduccion(
    IN p_idEmpleado INT,
    IN p_idOrden INT,
    IN p_cantidadProducida DECIMAL(10,3),
    IN p_estado VARCHAR(30)
)
BEGIN
    UPDATE ordenesproduccion
    SET cantidadProducida = p_cantidadProducida,
        estado = p_estado
    WHERE idOrdenProduccion = p_idOrden;

    SELECT '1' AS ban, 'Orden actualizada correctamente.' AS msg;
END$$

DELIMITER ;