:on error exit
BEGIN TRANSACTION;
:r Scripts/20261210_PolizaUnicaRequisicion.sql
GO
DECLARE @Id int; EXEC CONTA.SP_UnificarPolizaRequisicion 3010,1,1,@Id OUTPUT; SELECT @Id AS PolizaGeneral; SELECT COUNT(*) AS Movimientos FROM CONTA.PolizaDetalle WHERE FKIdPoliza_CONTA=@Id; ROLLBACK;
