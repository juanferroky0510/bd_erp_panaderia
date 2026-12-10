USE erp_panaderia;

DELIMITER $$

DROP PROCEDURE IF EXISTS spBuscarMovimientos$$

CREATE PROCEDURE spBuscarMovimientos(
    IN p_busqueda VARCHAR(100),
    IN p_tipoMovimiento VARCHAR(45),
    IN p_fechaInicio DATE,
    IN p_fechaFin DATE
)
BEGIN
    SELECT 
        m.idMovimientoInventario,
        m.idMovimientoInventario AS idMovimiento,
        m.tipoMovimiento,
        m.cantidad,
        m.costoAplicado,
        m.fechaActualizacion,
        m.fechaActualizacion AS fechaMovimiento,
        m.causaMerma,
        m.causaMerma AS observaciones,
        m.inventario_idinventario AS idInventario,
        p.idProducto,
        p.nombreProducto,
        u.nombreUnidad,
        u.abreviatura,
        CONCAT(e.nombreEmpleado, ' ', e.apellidoPaterno) AS nombreEmpleado
    FROM movimientosinventario m
    INNER JOIN inventario i ON m.inventario_idinventario = i.idinventario
    INNER JOIN productos p ON i.productos_idProducto = p.idProducto
    LEFT JOIN unidadesmedida u ON p.unidadesMedida_idUnidadMedida = u.idUnidadMedida
    LEFT JOIN empleados e ON m.empleados_idEmpleado = e.idEmpleado
    WHERE (p_busqueda IS NULL OR p_busqueda = '' 
           OR p.nombreProducto LIKE CONCAT('%', p_busqueda, '%')
           OR m.causaMerma LIKE CONCAT('%', p_busqueda, '%'))
      AND (p_tipoMovimiento IS NULL OR p_tipoMovimiento = '' 
           OR m.tipoMovimiento = p_tipoMovimiento)
      AND (p_fechaInicio IS NULL OR DATE(m.fechaActualizacion) >= p_fechaInicio)
      AND (p_fechaFin IS NULL OR DATE(m.fechaActualizacion) <= p_fechaFin)
    ORDER BY m.fechaActualizacion DESC, m.idMovimientoInventario DESC;
END$$

DELIMITER ;