/* Corrige la selección de matriz sin modificar presupuestos ni cuentas existentes.
   Repetible. Recuperación: restaurar la definición previa del procedimiento.
   Requiere la versión con validación de matriz por programa/partida.
*/
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @definition nvarchar(max) = OBJECT_DEFINITION(OBJECT_ID(N'PRES.SP_MantenimientoEgresoAutorizado'));
IF @definition IS NULL THROW 51000, 'No existe el procedimiento esperado.', 1;
DECLARE @old nvarchar(max) = N'AND mc.FKIdPartida_SIS = @FKIdPartida_CONTA';
DECLARE @guard nvarchar(max) = N'AND mc.FKIdPartida_SIS = @FKIdPartida_CONTA
              AND mc.FKIdTipoGasto_PRES = @FKIdTipoGasto_PRES
              AND EXISTS (SELECT 1 FROM CONTA.CuentaContable c WHERE c.PKIdCuentaContable = mc.FKIdCuentaContableAprobado AND c.Activo = 1 AND c.FKIdEmpresa_SIS = @FKIdEmpresa_SIS)
              AND EXISTS (SELECT 1 FROM CONTA.CuentaContable c WHERE c.PKIdCuentaContable = mc.FKIdCuentaContablePorEjercer AND c.Activo = 1 AND c.FKIdEmpresa_SIS = @FKIdEmpresa_SIS)';
IF CHARINDEX(N'AND mc.FKIdTipoGasto_PRES = @FKIdTipoGasto_PRES', @definition) > 0
BEGIN
    PRINT 'La selección por tipo de gasto ya está aplicada.';
    RETURN;
END;
IF CHARINDEX(@old, @definition) = 0
    THROW 51001, 'Definición incompatible: no se aplicó ningún cambio.', 1;
SET @definition = REPLACE(@definition, @old, @guard);
SET @definition = REPLACE(@definition, N'CREATE PROCEDURE', N'ALTER PROCEDURE');
SET @definition = REPLACE(@definition, N'CREATE PROC ', N'ALTER PROC ');
BEGIN TRANSACTION;
EXEC sys.sp_executesql @definition;
COMMIT TRANSACTION;
PRINT 'Matriz seleccionada por ejercicio, programa, partida, tipo de gasto y empresa de sus cuentas.';
