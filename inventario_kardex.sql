-- NEXORA ERP - INVENTARIO Y KARDEX
-- Instalacion sobre esquema original, una sola vez.
-- Requiere inventario vacio antes de agregar la relacion obligatoria.
-- Revisar unidades existentes y dependencias de llaves antes de ejecutar.
-- No ejecutar sobre una base ya actualizada.

USE erp_panaderia;

ALTER TABLE productos
ADD COLUMN imagenProducto VARCHAR(255) NULL
AFTER precioVenta;

ALTER TABLE inventario
ADD COLUMN productos_idProducto INT NOT NULL
AFTER idinventario;

ALTER TABLE inventario
ADD CONSTRAINT fk_inventario_producto
FOREIGN KEY (productos_idProducto)
REFERENCES productos(idProducto)
ON DELETE RESTRICT
ON UPDATE CASCADE;

INSERT INTO unidadesmedida
(nombreUnidad, abreviatura)
VALUES
('Pieza', 'pza'),
('Kilogramo', 'kg'),
('Gramo', 'g'),
('Litro', 'L'),
('Mililitro', 'ml'),
('Paquete', 'paq'),
('Caja', 'cja'),
('Docena', 'doc');

ALTER TABLE inventario
DROP PRIMARY KEY,
ADD PRIMARY KEY (idinventario);

ALTER TABLE inventario
MODIFY COLUMN compras_idCompra INT NULL;

ALTER TABLE inventario
ADD COLUMN origenInventario
ENUM('INICIAL', 'COMPRA', 'PRODUCCION')
NOT NULL DEFAULT 'COMPRA'
AFTER productos_idProducto;

CREATE OR REPLACE VIEW vwRptUnidadesMedida AS
SELECT
    idUnidadMedida,
    nombreUnidad,
    abreviatura
FROM unidadesmedida;

CREATE OR REPLACE VIEW vwRptProductos AS
SELECT
    p.idProducto,
    CONCAT(
        'P',
        LPAD(
            p.idProducto,
            GREATEST(3, LENGTH(p.idProducto)),
            '0'
        )
    ) AS folioProducto,
    p.nombreProducto,
    p.descripcionProducto,
    p.tipoProducto,
    p.estado,
    p.stockMinimo,
    p.costoPromedio,
    p.precioVenta,
    p.imagenProducto,

    u.idUnidadMedida,
    u.nombreUnidad,
    u.abreviatura,

    COALESCE(i.existencias, 0) AS existencias,

    CASE
        WHEN COALESCE(i.existencias, 0) = 0
            THEN 'SIN EXISTENCIAS'
        WHEN COALESCE(i.existencias, 0) <= p.stockMinimo
            THEN 'STOCK BAJO'
        ELSE 'DISPONIBLE'
    END AS estadoStock

FROM productos p

INNER JOIN unidadesmedida u
    ON p.unidadesMedida_idUnidadMedida =
       u.idUnidadMedida

LEFT JOIN (
    SELECT
        productos_idProducto,
        SUM(cantidadDisponible) AS existencias
    FROM inventario
    GROUP BY productos_idProducto
) i
    ON p.idProducto = i.productos_idProducto;

CREATE OR REPLACE VIEW vwRptInventario AS
SELECT
    i.idinventario AS idInventario,
    p.idProducto,
    p.nombreProducto,
    p.tipoProducto,
    p.imagenProducto,
    u.nombreUnidad,
    u.abreviatura,

    i.origenInventario,
    i.fechaIngreso,
    i.fechaCaducidad,
    i.cantidadInicial,
    i.cantidadDisponible,
    i.costoUnitario,
    i.compras_idCompra AS idCompra,

    CASE
        WHEN i.cantidadDisponible <= 0
            THEN 'AGOTADO'
        WHEN i.fechaCaducidad < CURDATE()
            THEN 'CADUCADO'
        WHEN i.fechaCaducidad <=
             DATE_ADD(CURDATE(), INTERVAL 3 DAY)
            THEN 'POR CADUCAR'
        ELSE 'DISPONIBLE'
    END AS estadoLote

FROM inventario i

INNER JOIN productos p
    ON i.productos_idProducto = p.idProducto

INNER JOIN unidadesmedida u
    ON p.unidadesMedida_idUnidadMedida =
       u.idUnidadMedida;

DROP PROCEDURE IF EXISTS spBuscarProducto;

DELIMITER $$

CREATE PROCEDURE spBuscarProducto(
    IN pBusqueda VARCHAR(100)
)
BEGIN

    SET pBusqueda = TRIM(IFNULL(pBusqueda, ''));

    SELECT *
    FROM vwRptProductos
    WHERE
        pBusqueda = ''
        OR CAST(idProducto AS CHAR) = pBusqueda
        OR folioProducto LIKE CONCAT('%', pBusqueda, '%')
        OR nombreProducto LIKE CONCAT('%', pBusqueda, '%')
        OR tipoProducto LIKE CONCAT('%', pBusqueda, '%')
        OR descripcionProducto LIKE CONCAT('%', pBusqueda, '%')
    ORDER BY idProducto ASC;

END$$

DELIMITER ;

DROP PROCEDURE IF EXISTS spObtenerProducto;

DELIMITER $$

CREATE PROCEDURE spObtenerProducto(
    IN pIdProducto INT
)
BEGIN

    SELECT *
    FROM vwRptProductos
    WHERE idProducto = pIdProducto;

END$$

DELIMITER ;

DROP PROCEDURE IF EXISTS spInsertarProducto;

DELIMITER $$

CREATE PROCEDURE spInsertarProducto(
    IN pNombreProducto VARCHAR(45),
    IN pDescripcionProducto VARCHAR(100),
    IN pTipoProducto VARCHAR(45),
    IN pStockMinimo INT,
    IN pCostoPromedio DECIMAL(10,2),
    IN pPrecioVenta DECIMAL(10,2),
    IN pImagenProducto VARCHAR(255),
    IN pIdUnidadMedida INT
)
principal: BEGIN

    DECLARE vIdProducto INT;

    -- Limpiar los campos de texto

    SET pNombreProducto = TRIM(IFNULL(pNombreProducto, ''));
    SET pDescripcionProducto = NULLIF(TRIM(pDescripcionProducto), '');
    SET pTipoProducto = UPPER(TRIM(IFNULL(pTipoProducto, '')));
    SET pImagenProducto = NULLIF(TRIM(pImagenProducto), '');

    -- Validar nombre

    IF pNombreProducto = '' THEN

        SELECT
            '0' AS ban,
            'El nombre del producto es obligatorio.' AS msg;

        LEAVE principal;

    END IF;

    -- Validar tipo de producto

    IF pTipoProducto = '' THEN

        SELECT
            '0' AS ban,
            'El tipo de producto es obligatorio.' AS msg;

        LEAVE principal;

    END IF;

    -- Validar productos duplicados

    IF EXISTS (
        SELECT 1
        FROM productos
        WHERE nombreProducto = pNombreProducto
    ) THEN

        SELECT
            '0' AS ban,
            'Ya existe un producto con ese nombre.' AS msg;

        LEAVE principal;

    END IF;

    -- Validar stock minimo

    IF pStockMinimo IS NULL OR pStockMinimo < 0 THEN

        SELECT
            '0' AS ban,
            'El stock minimo debe ser mayor o igual a cero.' AS msg;

        LEAVE principal;

    END IF;

    -- Validar costo promedio

    IF pCostoPromedio IS NULL OR pCostoPromedio < 0 THEN

        SELECT
            '0' AS ban,
            'El costo promedio no puede ser negativo.' AS msg;

        LEAVE principal;

    END IF;

    -- Validar precio de venta

    IF pPrecioVenta IS NULL OR pPrecioVenta < 0 THEN

        SELECT
            '0' AS ban,
            'El precio de venta no puede ser negativo.' AS msg;

        LEAVE principal;

    END IF;

    -- Validar unidad de medida

    IF NOT EXISTS (
        SELECT 1
        FROM unidadesmedida
        WHERE idUnidadMedida = pIdUnidadMedida
    ) THEN

        SELECT
            '0' AS ban,
            'La unidad de medida seleccionada no existe.' AS msg;

        LEAVE principal;

    END IF;

    -- Registrar producto

    INSERT INTO productos (
        nombreProducto,
        descripcionProducto,
        tipoProducto,
        estado,
        stockMinimo,
        costoPromedio,
        precioVenta,
        imagenProducto,
        unidadesMedida_idUnidadMedida
    )
    VALUES (
        pNombreProducto,
        pDescripcionProducto,
        pTipoProducto,
        'ACTIVO',
        pStockMinimo,
        pCostoPromedio,
        pPrecioVenta,
        pImagenProducto,
        pIdUnidadMedida
    );

    SET vIdProducto = LAST_INSERT_ID();

    SELECT
        '1' AS ban,
        'Producto registrado correctamente.' AS msg,
        vIdProducto AS idProducto;

END$$

DELIMITER ;

DROP PROCEDURE IF EXISTS spActualizarProducto;

DELIMITER $$

CREATE PROCEDURE spActualizarProducto(
    IN pIdProducto INT,
    IN pNombreProducto VARCHAR(45),
    IN pDescripcionProducto VARCHAR(100),
    IN pTipoProducto VARCHAR(45),
    IN pStockMinimo INT,
    IN pCostoPromedio DECIMAL(10,2),
    IN pPrecioVenta DECIMAL(10,2),
    IN pImagenProducto VARCHAR(255),
    IN pIdUnidadMedida INT
)
principal: BEGIN

    -- Limpiar campos de texto

    SET pNombreProducto = TRIM(IFNULL(pNombreProducto, ''));
    SET pDescripcionProducto = NULLIF(TRIM(pDescripcionProducto), '');
    SET pTipoProducto = UPPER(TRIM(IFNULL(pTipoProducto, '')));
    SET pImagenProducto = NULLIF(TRIM(pImagenProducto), '');

    -- Validar existencia del producto

    IF NOT EXISTS (
        SELECT 1
        FROM productos
        WHERE idProducto = pIdProducto
    ) THEN

        SELECT
            '0' AS ban,
            'El producto no existe.' AS msg;

        LEAVE principal;

    END IF;

    -- Validar estado del producto

    IF NOT EXISTS (
        SELECT 1
        FROM productos
        WHERE idProducto = pIdProducto
        AND estado = 'ACTIVO'
    ) THEN

        SELECT
            '0' AS ban,
            'No se puede actualizar un producto inactivo.' AS msg;

        LEAVE principal;

    END IF;

    -- Validar nombre

    IF pNombreProducto = '' THEN

        SELECT
            '0' AS ban,
            'El nombre del producto es obligatorio.' AS msg;

        LEAVE principal;

    END IF;

    -- Validar tipo de producto

    IF pTipoProducto = '' THEN

        SELECT
            '0' AS ban,
            'El tipo de producto es obligatorio.' AS msg;

        LEAVE principal;

    END IF;

    -- Validar nombres duplicados

    IF EXISTS (
        SELECT 1
        FROM productos
        WHERE nombreProducto = pNombreProducto
        AND idProducto <> pIdProducto
    ) THEN

        SELECT
            '0' AS ban,
            'Ya existe otro producto con ese nombre.' AS msg;

        LEAVE principal;

    END IF;

    -- Validar stock minimo

    IF pStockMinimo IS NULL OR pStockMinimo < 0 THEN

        SELECT
            '0' AS ban,
            'El stock minimo debe ser mayor o igual a cero.' AS msg;

        LEAVE principal;

    END IF;

    -- Validar costo promedio

    IF pCostoPromedio IS NULL OR pCostoPromedio < 0 THEN

        SELECT
            '0' AS ban,
            'El costo promedio no puede ser negativo.' AS msg;

        LEAVE principal;

    END IF;

    -- Validar precio de venta

    IF pPrecioVenta IS NULL OR pPrecioVenta < 0 THEN

        SELECT
            '0' AS ban,
            'El precio de venta no puede ser negativo.' AS msg;

        LEAVE principal;

    END IF;

    -- Validar unidad de medida

    IF NOT EXISTS (
        SELECT 1
        FROM unidadesmedida
        WHERE idUnidadMedida = pIdUnidadMedida
    ) THEN

        SELECT
            '0' AS ban,
            'La unidad de medida seleccionada no existe.' AS msg;

        LEAVE principal;

    END IF;

    -- Proteger la unidad de medida y el costo
    -- cuando ya existen lotes de inventario

    IF EXISTS (
        SELECT 1
        FROM inventario
        WHERE productos_idProducto = pIdProducto
    ) AND EXISTS (
        SELECT 1
        FROM productos
        WHERE idProducto = pIdProducto
        AND (
            NOT (unidadesMedida_idUnidadMedida <=> pIdUnidadMedida)
            OR NOT (costoPromedio <=> pCostoPromedio)
            OR NOT (tipoProducto <=> pTipoProducto)
        )
    ) THEN

        SELECT
            '0' AS ban,
            'No se puede cambiar la unidad, tipo o costo de un producto con lotes registrados.' AS msg;

        LEAVE principal;

    END IF;

    -- Actualizar producto

    UPDATE productos
    SET
        nombreProducto = pNombreProducto,
        descripcionProducto = pDescripcionProducto,
        tipoProducto = pTipoProducto,
        stockMinimo = pStockMinimo,
        costoPromedio = pCostoPromedio,
        precioVenta = pPrecioVenta,
        imagenProducto = pImagenProducto,
        unidadesMedida_idUnidadMedida = pIdUnidadMedida
    WHERE idProducto = pIdProducto;

    SELECT
        '1' AS ban,
        'Producto actualizado correctamente.' AS msg,
        pIdProducto AS idProducto;

END$$

DELIMITER ;

DROP PROCEDURE IF EXISTS spBajaProducto;

DELIMITER $$

CREATE PROCEDURE spBajaProducto(
    IN pIdProducto INT
)
principal: BEGIN

    -- Validar existencia del producto

    IF NOT EXISTS (
        SELECT 1
        FROM productos
        WHERE idProducto = pIdProducto
    ) THEN

        SELECT
            '0' AS ban,
            'El producto no existe.' AS msg;

        LEAVE principal;

    END IF;

    -- Validar estado del producto

    IF NOT EXISTS (
        SELECT 1
        FROM productos
        WHERE idProducto = pIdProducto
        AND estado = 'ACTIVO'
    ) THEN

        SELECT
            '0' AS ban,
            'El producto ya se encuentra inactivo.' AS msg;

        LEAVE principal;

    END IF;

    -- Validar existencias disponibles

    IF EXISTS (
        SELECT 1
        FROM inventario
        WHERE productos_idProducto = pIdProducto
        AND cantidadDisponible > 0
    ) THEN

        SELECT
            '0' AS ban,
            'No se puede dar de baja un producto con existencias disponibles.' AS msg;

        LEAVE principal;

    END IF;

    -- Realizar baja logica

    UPDATE productos
    SET estado = 'INACTIVO'
    WHERE idProducto = pIdProducto;

    SELECT
        '1' AS ban,
        'Producto dado de baja correctamente.' AS msg,
        pIdProducto AS idProducto;

END$$

DELIMITER ;

DROP PROCEDURE IF EXISTS spRegistrarLoteInventario;

DELIMITER $$

CREATE PROCEDURE spRegistrarLoteInventario(
    IN pIdProducto INT,
    IN pFechaCaducidad DATE,
    IN pCantidad DECIMAL(10,3),
    IN pCostoUnitario DECIMAL(10,2),
    IN pIdEmpleado INT
)
procedimiento: BEGIN

    DECLARE vIdInventario INT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;

        SELECT
            '0' AS ban,
            'Error al registrar el lote de inventario.' AS msg;
    END;

    -- Validar que el producto exista
    -- y se encuentre activo.

    IF NOT EXISTS (
        SELECT 1
        FROM productos
        WHERE idProducto = pIdProducto
        AND estado = 'ACTIVO'
    ) THEN

        SELECT
            '0' AS ban,
            'El producto no existe o se encuentra inactivo.' AS msg;

        LEAVE procedimiento;

    END IF;

    -- Validar cantidad.

    IF pCantidad IS NULL OR pCantidad <= 0 THEN

        SELECT
            '0' AS ban,
            'La cantidad debe ser mayor a cero.' AS msg;

        LEAVE procedimiento;

    END IF;

    -- Validar costo unitario.

    IF pCostoUnitario IS NULL OR pCostoUnitario < 0 THEN

        SELECT
            '0' AS ban,
            'El costo unitario no puede ser negativo ni nulo.' AS msg;

        LEAVE procedimiento;

    END IF;

    -- Validar fecha de caducidad.

    IF pFechaCaducidad IS NOT NULL
       AND pFechaCaducidad < CURDATE() THEN

        SELECT
            '0' AS ban,
            'La fecha de caducidad no puede ser anterior a la fecha actual.' AS msg;

        LEAVE procedimiento;

    END IF;

    -- Validar empleado.

    IF NOT EXISTS (
        SELECT 1
        FROM empleados
        WHERE idEmpleado = pIdEmpleado
        AND estado = 'ACTIVO'
    ) THEN

        SELECT
            '0' AS ban,
            'El empleado no existe o se encuentra inactivo.' AS msg;

        LEAVE procedimiento;

    END IF;

    START TRANSACTION;

    -- Registrar lote de inventario inicial.

    INSERT INTO inventario (
        productos_idProducto,
        origenInventario,
        fechaIngreso,
        fechaCaducidad,
        cantidadInicial,
        cantidadDisponible,
        costoUnitario,
        compras_idCompra
    )
    VALUES (
        pIdProducto,
        'INICIAL',
        NOW(),
        pFechaCaducidad,
        pCantidad,
        pCantidad,
        pCostoUnitario,
        NULL
    );

    SET vIdInventario = LAST_INSERT_ID();

    -- Registrar movimiento de entrada.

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
        'ENTRADA',
        pCantidad,
        pCostoUnitario,
        NOW(),
        NULL,
        pIdEmpleado,
        vIdInventario
    );

    COMMIT;

    SELECT
        '1' AS ban,
        'Lote de inventario registrado correctamente.' AS msg,
        vIdInventario AS idInventario;

END$$

DELIMITER ;

DROP PROCEDURE IF EXISTS spRegistrarSalidaFEFO;

DELIMITER $$

CREATE PROCEDURE spRegistrarSalidaFEFO(
    IN pIdProducto INT,
    IN pCantidad DECIMAL(10,3),
    IN pIdEmpleado INT
)
principal: BEGIN

    DECLARE vProductoValido INT DEFAULT 0;
    DECLARE vEmpleadoValido INT DEFAULT 0;

    DECLARE vIdInventario INT;
    DECLARE vDisponible DECIMAL(10,3);
    DECLARE vCostoUnitario DECIMAL(10,2);

    DECLARE vCantidadPendiente DECIMAL(10,3);
    DECLARE vCantidadSalida DECIMAL(10,3);

    DECLARE vCostoTotal DECIMAL(20,5) DEFAULT 0;
    DECLARE vLotesUtilizados INT DEFAULT 0;

    DECLARE vSinLote INT DEFAULT 0;

    DECLARE CONTINUE HANDLER FOR NOT FOUND
        SET vSinLote = 1;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;

        SELECT
            '0' AS ban,
            'Ocurrió un error al registrar la salida de inventario.'
                AS msg;
    END;

    -- Validar producto
    SELECT COUNT(*)
    INTO vProductoValido
    FROM productos
    WHERE idProducto = pIdProducto
        AND estado = 'ACTIVO';

    IF vProductoValido = 0 THEN
        SELECT
            '0' AS ban,
            'El producto no existe o se encuentra inactivo.'
                AS msg;

        LEAVE principal;
    END IF;

    -- Validar empleado
    SELECT COUNT(*)
    INTO vEmpleadoValido
    FROM empleados
    WHERE idEmpleado = pIdEmpleado
        AND estado = 'ACTIVO';

    IF vEmpleadoValido = 0 THEN
        SELECT
            '0' AS ban,
            'El empleado no existe o se encuentra inactivo.'
                AS msg;

        LEAVE principal;
    END IF;

    -- Validar cantidad
    IF pCantidad IS NULL OR pCantidad <= 0 THEN
        SELECT
            '0' AS ban,
            'La cantidad debe ser mayor a cero.' AS msg;

        LEAVE principal;
    END IF;

    SET vCantidadPendiente = pCantidad;

    START TRANSACTION;

    -- Consumir lotes mediante FEFO
    WHILE vCantidadPendiente > 0 DO

        SET vSinLote = 0;

        SELECT
            idinventario,
            cantidadDisponible,
            costoUnitario
        INTO
            vIdInventario,
            vDisponible,
            vCostoUnitario
        FROM inventario
        WHERE productos_idProducto = pIdProducto
            AND cantidadDisponible > 0
            AND (
                fechaCaducidad IS NULL
                OR fechaCaducidad >= CURDATE()
            )
        ORDER BY
            fechaCaducidad IS NULL,
            fechaCaducidad ASC,
            fechaIngreso ASC,
            idinventario ASC
        LIMIT 1
        FOR UPDATE;

        -- Validar existencias suficientes
        IF vSinLote = 1 THEN

            ROLLBACK;

            SELECT
                '0' AS ban,
                'No existen suficientes unidades disponibles.'
                    AS msg;

            LEAVE principal;

        END IF;

        -- Determinar cantidad a descontar
        SET vCantidadSalida = LEAST(
            vCantidadPendiente,
            vDisponible
        );

        -- Actualizar existencias del lote
        UPDATE inventario
        SET cantidadDisponible =
            cantidadDisponible - vCantidadSalida
        WHERE idinventario = vIdInventario;

        -- Registrar movimiento de salida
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
            vCantidadSalida,
            vCostoUnitario,
            NOW(),
            NULL,
            pIdEmpleado,
            vIdInventario
        );

        -- Acumular costo de la salida
        SET vCostoTotal = vCostoTotal +
            (vCantidadSalida * vCostoUnitario);

        SET vCantidadPendiente =
            vCantidadPendiente - vCantidadSalida;

        SET vLotesUtilizados = vLotesUtilizados + 1;

    END WHILE;

    COMMIT;

    SELECT
        '1' AS ban,
        'Salida de inventario registrada correctamente mediante FEFO.'
            AS msg,
        pIdProducto AS idProducto,
        pCantidad AS cantidadSalida,
        vLotesUtilizados AS lotesUtilizados,
        ROUND(vCostoTotal, 2) AS costoTotal;

END$$

DELIMITER ;

DROP PROCEDURE IF EXISTS spRegistrarMermaInventario;

DELIMITER $$

CREATE PROCEDURE spRegistrarMermaInventario(
    IN pIdInventario INT,
    IN pCantidad DECIMAL(10,3),
    IN pCausaMerma VARCHAR(100),
    IN pIdEmpleado INT
)
principal: BEGIN

    DECLARE vIdProducto INT;
    DECLARE vCantidadDisponible DECIMAL(10,3);
    DECLARE vCostoUnitario DECIMAL(10,2);
    DECLARE vCostoTotal DECIMAL(18,2);
    DECLARE vCausaMerma VARCHAR(100);
    DECLARE vLoteEncontrado INT DEFAULT 1;

    DECLARE CONTINUE HANDLER FOR NOT FOUND
        SET vLoteEncontrado = 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;

        SELECT
            '0' AS ban,
            'Ocurrió un error al registrar la merma.'
                AS msg;
    END;

    -- Limpiar causa de la merma
    SET vCausaMerma = NULLIF(TRIM(pCausaMerma), '');

    -- Validar cantidad
    IF pCantidad IS NULL OR pCantidad <= 0 THEN

        SELECT
            '0' AS ban,
            'La cantidad debe ser mayor a cero.' AS msg;

        LEAVE principal;

    END IF;

    -- Validar causa de la merma
    IF vCausaMerma IS NULL THEN

        SELECT
            '0' AS ban,
            'Debe indicar la causa de la merma.' AS msg;

        LEAVE principal;

    END IF;

    -- Validar empleado
    IF NOT EXISTS (
        SELECT 1
        FROM empleados
        WHERE idEmpleado = pIdEmpleado
            AND estado = 'ACTIVO'
    ) THEN

        SELECT
            '0' AS ban,
            'El empleado no existe o se encuentra inactivo.'
                AS msg;

        LEAVE principal;

    END IF;

    START TRANSACTION;

    -- Obtener y bloquear el lote
    SELECT
        productos_idProducto,
        cantidadDisponible,
        costoUnitario
    INTO
        vIdProducto,
        vCantidadDisponible,
        vCostoUnitario
    FROM inventario
    WHERE idinventario = pIdInventario
    FOR UPDATE;

    -- Validar existencia del lote
    IF vLoteEncontrado = 0 THEN

        ROLLBACK;

        SELECT
            '0' AS ban,
            'El lote de inventario no existe.' AS msg;

        LEAVE principal;

    END IF;

    -- Validar existencias disponibles
    IF vCantidadDisponible IS NULL
        OR vCantidadDisponible < pCantidad THEN

        ROLLBACK;

        SELECT
            '0' AS ban,
            'El lote no cuenta con suficientes existencias.'
                AS msg;

        LEAVE principal;

    END IF;

    -- Validar costo del lote
    IF vCostoUnitario IS NULL OR vCostoUnitario < 0 THEN

        ROLLBACK;

        SELECT
            '0' AS ban,
            'El lote no cuenta con un costo válido.' AS msg;

        LEAVE principal;

    END IF;

    -- Calcular costo de la merma
    SET vCostoTotal = ROUND(
        pCantidad * vCostoUnitario,
        2
    );

    -- Descontar existencias del lote
    UPDATE inventario
    SET cantidadDisponible =
        cantidadDisponible - pCantidad
    WHERE idinventario = pIdInventario;

    -- Registrar movimiento de merma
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
        'MERMA',
        pCantidad,
        vCostoUnitario,
        NOW(),
        vCausaMerma,
        pIdEmpleado,
        pIdInventario
    );

    COMMIT;

    -- Devolver resultado
    SELECT
        '1' AS ban,
        'Merma de inventario registrada correctamente.'
            AS msg,
        pIdInventario AS idInventario,
        vIdProducto AS idProducto,
        pCantidad AS cantidadMerma,
        vCantidadDisponible - pCantidad
            AS cantidadDisponible,
        vCostoTotal AS costoTotal,
        vCausaMerma AS causaMerma;

END$$

DELIMITER ;

CREATE OR REPLACE VIEW vwRptKardex AS
SELECT
    m.idMovimientoInventario,

    p.idProducto,
    p.nombreProducto,
    p.tipoProducto,

    u.nombreUnidad,
    u.abreviatura,

    i.idinventario AS idInventario,
    i.origenInventario,
    i.fechaCaducidad,

    m.tipoMovimiento,
    m.cantidad,
    m.costoAplicado,

    ROUND(
        m.cantidad * m.costoAplicado,
        2
    ) AS costoTotal,

    m.fechaActualizacion,

    DATE(m.fechaActualizacion) AS fechaMovimiento,

    TIME(m.fechaActualizacion) AS horaMovimiento,

    e.idEmpleado,

    TRIM(
        CONCAT_WS(
            ' ',
            e.nombreEmpleado,
            e.apellidoPaterno,
            e.apellidoMaterno
        )
    ) AS nombreEmpleado,

    m.causaMerma

FROM movimientosinventario m

INNER JOIN inventario i
    ON m.inventario_idinventario = i.idinventario

INNER JOIN productos p
    ON i.productos_idProducto = p.idProducto

INNER JOIN unidadesmedida u
    ON p.unidadesMedida_idUnidadMedida =
       u.idUnidadMedida

INNER JOIN empleados e
    ON m.empleados_idEmpleado = e.idEmpleado;

DROP PROCEDURE IF EXISTS spBuscarKardex;

DELIMITER $$

CREATE PROCEDURE spBuscarKardex(
    IN pBusqueda VARCHAR(100),
    IN pTipoMovimiento VARCHAR(45),
    IN pFechaInicio DATE,
    IN pFechaFin DATE
)
BEGIN

    DECLARE vBusqueda VARCHAR(100);
    DECLARE vTipoMovimiento VARCHAR(45);

    SET vBusqueda = TRIM(
        IFNULL(pBusqueda, '')
    );

    SET vTipoMovimiento = UPPER(
        TRIM(IFNULL(pTipoMovimiento, ''))
    );

    SELECT *
    FROM vwRptKardex

    WHERE
        (
            vBusqueda = ''

            OR nombreProducto LIKE
                CONCAT('%', vBusqueda, '%')

            OR nombreEmpleado LIKE
                CONCAT('%', vBusqueda, '%')

            OR CAST(idProducto AS CHAR) = vBusqueda

            OR CAST(idInventario AS CHAR) = vBusqueda

            OR CAST(idMovimientoInventario AS CHAR)
                = vBusqueda
        )

        AND
        (
            vTipoMovimiento = ''

            OR vTipoMovimiento = 'TODOS'

            OR tipoMovimiento = vTipoMovimiento
        )

        AND
        (
            pFechaInicio IS NULL

            OR fechaMovimiento >= pFechaInicio
        )

        AND
        (
            pFechaFin IS NULL

            OR fechaMovimiento <= pFechaFin
        )

    ORDER BY
        fechaActualizacion DESC,
        idMovimientoInventario DESC;

END$$

DELIMITER ;
