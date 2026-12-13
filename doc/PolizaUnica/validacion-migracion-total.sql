:on error exit
SET QUOTED_IDENTIFIER ON;
BEGIN TRANSACTION;
:r Scripts/20261210_PolizaUnicaRequisicion.sql
:r Scripts/20261210_PolizaUnica_Generadores.sql
GO
DECLARE @Req int,@Empresa int,@Usuario int;
DECLARE R CURSOR LOCAL FAST_FORWARD FOR SELECT PKIdRequisicion,FKIdEmpresa_SIS,UsuarioCreacion FROM ORCO.Requisicion ORDER BY PKIdRequisicion;
OPEN R; FETCH NEXT FROM R INTO @Req,@Empresa,@Usuario;
WHILE @@FETCH_STATUS=0 BEGIN EXEC CONTA.SP_UnificarPolizaRequisicion @Req,@Empresa,@Usuario; FETCH NEXT FROM R INTO @Req,@Empresa,@Usuario; END;
CLOSE R; DEALLOCATE R;
SELECT * FROM CONTA.PolizaRequisicion;
SELECT FKIdPoliza_CONTA,COUNT(*) AS Movimientos FROM CONTA.PolizaDetalle WHERE FKIdPoliza_CONTA IN(SELECT FKIdPoliza_CONTA FROM CONTA.PolizaRequisicion) GROUP BY FKIdPoliza_CONTA;
ROLLBACK;
