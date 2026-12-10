USE erp_panaderia;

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

    IF NOT EXISTS (SELECT 1 FROM recetas WHERE idRecetas = p_idRecetas) THEN
        SELECT '0' AS ban, 'La receta seleccionada no existe.' AS msg;

    ELSEIF p_cantidadPlaneada IS NULL OR p_cantidadPlaneada <= 0 THEN
        SELECT '0' AS ban, 'La cantidad planeada debe ser mayor a cero.' AS msg;

    ELSEIF NOT EXISTS (SELECT 1 FROM detallesreceta WHERE recetas_idRecetas = p_idRecetas) THEN
        SELECT '0' AS ban, 'Esta receta no tiene ingredientes asignados.' AS msg;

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

            -- Bloque aislado para el cursor FEFO
            BEGIN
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
            END;

            COMMIT;

            SELECT
                '1' AS ban,
                'Orden de producción creada y stock descontado mediante FEFO.' AS msg,
                v_idOrden AS idOrdenProduccion;
        END IF;
    END IF;
END$$

DELIMITER ;