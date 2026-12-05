-- ============================================================
--                   NEXORA ERP - PANADERIA
-- ============================================================
-- MODULO: MOVIMIENTOS DE INVENTARIO
-- BASE DE DATOS: erp_panaderia
--
-- FUNCIONALIDADES:
-- 1. Historial de movimientos de inventario.
-- 2. Calculo de existencias anteriores y posteriores.
-- 3. Consulta de entradas, salidas y mermas.
-- 4. Busqueda por producto.
-- 5. Filtro por tipo de movimiento.
-- 6. Filtro por rango de fechas.
--
-- DEPENDENCIAS:
-- Ejecutar previamente inventario_kardex.sql.
-- ============================================================

USE erp_panaderia;


-- ============================================================
-- 1. VISTA: vwRptMovimientos
-- ============================================================
-- Permite consultar el historial de movimientos y calcular
-- las existencias anteriores y posteriores de cada producto.
-- ============================================================

CREATE OR REPLACE VIEW vwRptMovimientos AS

SELECT

    k.*,

    -- --------------------------------------------------------
    -- EXISTENCIAS ANTERIORES AL MOVIMIENTO
    -- --------------------------------------------------------

    COALESCE(

        SUM(

            CASE

                WHEN k.tipoMovimiento = 'ENTRADA'
                    THEN k.cantidad

                WHEN k.tipoMovimiento IN ('SALIDA', 'MERMA')
                    THEN -k.cantidad

                ELSE 0

            END

        ) OVER (

            PARTITION BY k.idProducto

            ORDER BY
                k.fechaActualizacion,
                k.idMovimientoInventario

            ROWS BETWEEN UNBOUNDED PRECEDING
            AND 1 PRECEDING

        ),

        0

    ) AS stockAnterior,


    -- --------------------------------------------------------
    -- EXISTENCIAS POSTERIORES AL MOVIMIENTO
    -- --------------------------------------------------------

    SUM(

        CASE

            WHEN k.tipoMovimiento = 'ENTRADA'
                THEN k.cantidad

            WHEN k.tipoMovimiento IN ('SALIDA', 'MERMA')
                THEN -k.cantidad

            ELSE 0

        END

    ) OVER (

        PARTITION BY k.idProducto

        ORDER BY
            k.fechaActualizacion,
            k.idMovimientoInventario

        ROWS BETWEEN UNBOUNDED PRECEDING
        AND CURRENT ROW

    ) AS stockPosterior

FROM vwRptKardex AS k;


-- ============================================================
-- 2. PROCEDIMIENTO ALMACENADO: spBuscarMovimientos
-- ============================================================
-- Permite consultar los movimientos registrados mediante:
--
-- pBusqueda: Nombre del producto.
-- pTipoMovimiento: ENTRADA, SALIDA o MERMA.
-- pFechaInicio: Fecha inicial de la consulta.
-- pFechaFin: Fecha final de la consulta.
--
-- Si los parametros estan vacios o son NULL,
-- se muestran todos los movimientos correspondientes.
-- ============================================================

DROP PROCEDURE IF EXISTS spBuscarMovimientos;

DELIMITER $$

CREATE PROCEDURE spBuscarMovimientos(

    IN pBusqueda VARCHAR(100),

    IN pTipoMovimiento VARCHAR(45),

    IN pFechaInicio DATE,

    IN pFechaFin DATE

)
BEGIN

    SELECT

        m.*

    FROM vwRptMovimientos AS m

    WHERE

        -- ----------------------------------------------------
        -- FILTRO POR NOMBRE DEL PRODUCTO
        -- ----------------------------------------------------

        (
            pBusqueda IS NULL

            OR TRIM(pBusqueda) = ''

            OR m.nombreProducto LIKE CONCAT(
                '%',
                TRIM(pBusqueda),
                '%'
            )
        )

        AND

        -- ----------------------------------------------------
        -- FILTRO POR TIPO DE MOVIMIENTO
        -- ----------------------------------------------------

        (
            pTipoMovimiento IS NULL

            OR TRIM(pTipoMovimiento) = ''

            OR m.tipoMovimiento = UPPER(
                TRIM(pTipoMovimiento)
            )
        )

        AND

        -- ----------------------------------------------------
        -- FILTRO POR FECHA INICIAL
        -- ----------------------------------------------------

        (
            pFechaInicio IS NULL

            OR m.fechaMovimiento >= pFechaInicio
        )

        AND

        -- ----------------------------------------------------
        -- FILTRO POR FECHA FINAL
        -- ----------------------------------------------------

        (
            pFechaFin IS NULL

            OR m.fechaMovimiento <= pFechaFin
        )

    -- --------------------------------------------------------
    -- ORDENAR DEL MOVIMIENTO MAS RECIENTE AL MAS ANTIGUO
    -- --------------------------------------------------------

    ORDER BY

        m.fechaActualizacion DESC,

        m.idMovimientoInventario DESC;

END$$

DELIMITER ;


-- ============================================================
-- 3. CONSULTAS DE PRUEBA
-- ============================================================
-- Las consultas se encuentran comentadas para evitar
-- su ejecucion automatica al instalar el modulo.
-- ============================================================


-- PRUEBA 1: Consultar la vista completa.

-- SELECT * FROM vwRptMovimientos;


-- PRUEBA 2: Consultar todos los movimientos.

-- CALL spBuscarMovimientos('', '', NULL, NULL);


-- PRUEBA 3: Buscar movimientos de un producto.

-- CALL spBuscarMovimientos('Harina', '', NULL, NULL);


-- PRUEBA 4: Consultar entradas.

-- CALL spBuscarMovimientos('', 'ENTRADA', NULL, NULL);


-- PRUEBA 5: Consultar salidas.

-- CALL spBuscarMovimientos('', 'SALIDA', NULL, NULL);


-- PRUEBA 6: Consultar mermas.

-- CALL spBuscarMovimientos('', 'MERMA', NULL, NULL);


-- PRUEBA 7: Consultar movimientos por fecha.

/*
CALL spBuscarMovimientos(
    '',
    '',
    '2026-12-05',
    '2026-12-05'
);
*/


-- PRUEBA 8: Combinar filtros.

/*
CALL spBuscarMovimientos(
    'Harina',
    'MERMA',
    '2026-12-05',
    '2026-12-05'
);
*/


-- PRUEBA 9: Buscar un producto inexistente.

/*
CALL spBuscarMovimientos(
    'Chocolate inexistente',
    '',
    NULL,
    NULL
);
*/


-- ============================================================
-- FIN DEL MODULO DE MOVIMIENTOS DE INVENTARIO
-- ============================================================

