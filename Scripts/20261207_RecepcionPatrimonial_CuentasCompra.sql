/* Recepción de compra: activo de la matriz de capital contra auxiliar del proveedor.
   No altera pólizas existentes. Requiere la transacción del proceso de generación.
   Volver a desplegar la definición anterior revierte el cambio de procedimiento.
*/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE [ALMA].[SP_CerrarRecepcionPatrimonial]
 @DetalleOrdenCompraId INT,@EmpresaId INT,@UsuarioId INT
AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF @@TRANCOUNT=0 THROW 51000,'La recepción patrimonial debe ejecutarse dentro de una transacción.',1;
 DECLARE @OrdenId INT,@PolizaId INT,@Abono INT,@Total DECIMAL(20,4),@Fecha DATE,@AnioId INT,@ProgramaId INT,@TipoGastoId INT;
 SELECT @OrdenId=oc.PKIdOrdenCompra,@Fecha=oc.FechaOrdenCompra,@PolizaId=oc.FKIdPoliza_CONTA,
        @ProgramaId=r.FKIdPrograma_PRES,@TipoGastoId=r.FKIdTipoGasto_PRES,@Abono=p.FKIdCuentaContable_SIS
 FROM ORCO.OrdenCompra oc WITH(UPDLOCK,HOLDLOCK)
 JOIN ORCO.OrdenCompraDetalle d ON d.FKIdOrdenCompra_ORCO=oc.PKIdOrdenCompra AND d.PKIdOrdenCompraDetalle=@DetalleOrdenCompraId AND d.Activo=1
 JOIN ORCO.Requisicion r ON r.PKIdRequisicion=oc.FKIdRequisicion_ORCO AND r.FKIdEmpresa_SIS=@EmpresaId AND r.Activo=1
 JOIN SIS.Proveedor p ON p.PKIdProveedor=oc.FKIdProveedor_SIS AND p.Activo=1
 WHERE oc.Activo=1 AND oc.FKIdEmpresa_SIS=@EmpresaId AND oc.FKIdEstatusOrdenCompra_ORCO IN(2,3,4,5);
 IF @OrdenId IS NULL THROW 51000,'La orden no pertenece a la empresa actual o no está autorizada.',1;
 IF EXISTS(SELECT 1 FROM ORCO.OrdenCompraDetalle d WHERE d.FKIdOrdenCompra_ORCO=@OrdenId AND d.Activo=1 AND
   (d.CantidadSolicitada<=0 OR d.CantidadRecibida<>d.CantidadSolicitada OR d.CantidadRecibida<>FLOOR(d.CantidadRecibida) OR
    (SELECT COUNT(*) FROM ALMA.Bien b WHERE b.FKIdDetalleOrdenCompra_ORCO=d.PKIdOrdenCompraDetalle AND b.Activo=1 AND b.FKIdEmpresa_SIS=@EmpresaId)<>d.CantidadRecibida))
 BEGIN
   UPDATE ORCO.OrdenCompra SET FKIdEstatusOrdenCompra_ORCO=3,FechaModificacion=SYSDATETIME(),UsuarioModificacion=@UsuarioId WHERE PKIdOrdenCompra=@OrdenId;
   RETURN;
 END;
 SELECT @AnioId=PKIdAnio FROM SIS.Anio WHERE Clave=YEAR(@Fecha) AND Activo=1;
 IF @AnioId IS NULL THROW 51000,'No existe ejercicio activo para la recepción.',1;
 IF @PolizaId IS NOT NULL RETURN;
 IF NOT EXISTS(SELECT 1 FROM CONTA.CuentaContable WHERE PKIdCuentaContable=@Abono AND Activo=1 AND FKIdEmpresa_SIS=@EmpresaId AND NivelCuenta=7 AND ClaveOrd LIKE '2 1 1 2%')
    THROW 51000,'El proveedor necesita una cuenta auxiliar activa de la empresa, naturaleza 2 1 1 2.',1;
 DECLARE @Lineas TABLE(Detalle int PRIMARY KEY,Cuenta int,Importe decimal(20,4));
 INSERT @Lineas(Detalle,Cuenta,Importe)
 SELECT d.PKIdOrdenCompraDetalle,mc.FKIdCuentaContableGasto,SUM(ISNULL(b.Costo,b.ValorActual))
 FROM ORCO.OrdenCompraDetalle d
 JOIN ALMA.Bien b ON b.FKIdDetalleOrdenCompra_ORCO=d.PKIdOrdenCompraDetalle AND b.Activo=1 AND b.FKIdEmpresa_SIS=@EmpresaId
 JOIN ALMA.TipoBien t ON t.PKIdTipoBien=d.FKIdTipoBien_ALMA AND t.Activo=1
 JOIN CONTA.Partida pa ON pa.PKIdPartida=t.FKIdPartida_CONTA AND pa.Activo=1 AND pa.Clave LIKE '5%'
 JOIN CONTA.MatrizConversion mc ON mc.FKIdAnio_SIS=@AnioId AND mc.FKIdPrograma_PRES=@ProgramaId
      AND mc.FKIdTipoGasto_PRES=@TipoGastoId AND mc.FKIdPartida_SIS=t.FKIdPartida_CONTA AND mc.Activo=1
 JOIN CONTA.CuentaContable c ON c.PKIdCuentaContable=mc.FKIdCuentaContableGasto AND c.Activo=1
      AND c.FKIdEmpresa_SIS=@EmpresaId AND c.NivelCuenta=7 AND c.ClaveOrd LIKE '1 2%'
 WHERE d.FKIdOrdenCompra_ORCO=@OrdenId AND d.Activo=1
 GROUP BY d.PKIdOrdenCompraDetalle,mc.FKIdCuentaContableGasto;
 IF (SELECT COUNT(*) FROM @Lineas)<>(SELECT COUNT(*) FROM ORCO.OrdenCompraDetalle WHERE FKIdOrdenCompra_ORCO=@OrdenId AND Activo=1)
 OR EXISTS(SELECT 1 FROM @Lineas WHERE Importe IS NULL OR Importe<=0)
    THROW 51000,'Cada renglón necesita una matriz de capital válida con cuenta de activo de la empresa.',1;
 SELECT @Total=SUM(Importe) FROM @Lineas;
 IF ISNULL(@Total,0)<=0 THROW 51000,'No hay importe patrimonial válido.',1;
 INSERT CONTA.Poliza(FKIdAnio_SIS,FKIdMes_SIS,FKIdTipoPoliza_SIS,ClavePoliza,NombrePoliza,FechaPoliza,
   EstaBalanceado,Activo,FechaCreacion,UsuarioCreacion,PermitirModificar,Autorizado)
 VALUES(@AnioId,MONTH(@Fecha),1,CONCAT('EP',@OrdenId),CONCAT('Entrada patrimonial OC ',@OrdenId),@Fecha,1,1,SYSDATETIME(),@UsuarioId,0,0);
 SET @PolizaId=SCOPE_IDENTITY();
 INSERT CONTA.PolizaDetalle(FKIdCuentaContable_CONTA,FKIdPoliza_CONTA,Descripcion,ImporteDebe,ImporteHaber,
   FKIdReferencia,FKIdTipoDetallePoliza_SIS,Activo,FechaCreacion,UsuarioCreacion)
 SELECT Cuenta,@PolizaId,CONCAT(N'Activo patrimonial adquirido, OC ',@OrdenId,N', detalle ',Detalle),Importe,0,@OrdenId,3,1,SYSDATETIME(),@UsuarioId FROM @Lineas;
 INSERT CONTA.PolizaDetalle(FKIdCuentaContable_CONTA,FKIdPoliza_CONTA,Descripcion,ImporteDebe,ImporteHaber,
   FKIdReferencia,FKIdTipoDetallePoliza_SIS,Activo,FechaCreacion,UsuarioCreacion)
 VALUES(@Abono,@PolizaId,N'Obligación con proveedor por bienes patrimoniales recibidos',0,@Total,@OrdenId,4,1,SYSDATETIME(),@UsuarioId);
 UPDATE ORCO.OrdenCompra SET FKIdPoliza_CONTA=@PolizaId,FKIdEstatusOrdenCompra_ORCO=4,
   FechaModificacion=SYSDATETIME(),UsuarioModificacion=@UsuarioId WHERE PKIdOrdenCompra=@OrdenId;
 UPDATE b SET esContabilizado=1,FechaModificacion=SYSDATETIME(),UsuarioModificacion=@UsuarioId
 FROM ALMA.Bien b JOIN ORCO.OrdenCompraDetalle d ON d.PKIdOrdenCompraDetalle=b.FKIdDetalleOrdenCompra_ORCO
 WHERE d.FKIdOrdenCompra_ORCO=@OrdenId AND b.Activo=1 AND b.FKIdEmpresa_SIS=@EmpresaId;
END;
