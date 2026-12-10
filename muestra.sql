USE erp_panaderia;
SHOW PROCEDURE STATUS WHERE Db = 'erp_panaderia';






SHOW PROCEDURE STATUS
WHERE Db = 'erp_panaderia'
  AND Name IN (
    'spInsertarReceta',
    'spGuardarDetalleReceta',
    'spCrearOrdenProduccion',
    'spBuscarReceta',
    'spBuscarOrdenProduccion',
    'spActualizarOrdenProduccion',
    'spValidarAcceso'
  );