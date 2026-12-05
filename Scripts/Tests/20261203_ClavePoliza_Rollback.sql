SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
BEGIN TRANSACTION;
DECLARE @code int,@key1 nvarchar(10),@key2 nvarchar(10),@error nvarchar(max),@depth int=@@TRANCOUNT;
DECLARE @year int,@month int,@type int;
SELECT @year=FKIdAnio_SIS,@month=FKIdMes_SIS,@type=FKIdTipoPoliza_SIS
FROM CONTA.Poliza WHERE PKIdPoliza=2038 AND ClavePoliza=N'13';
IF @year IS NULL THROW 51000,'No existe la póliza de referencia para reproducir la colisión.',1;
-- Reproduce el contador atrasado que devolvía 13.
UPDATE CONTA.ConsecutivoPoliza SET UltimoValor=12-@month
WHERE FK_IdAnio__SIS=@year AND FK_IdMes__SIS=@month AND FK_IdTipoPoliza__SIS=@type;
EXEC @code=CONTA.SP_CREATE_ClavePoliza @year,@month,@type,1,@key1 OUTPUT,@error OUTPUT;
IF @code<>0 THROW 51000,'Falló la primera reserva.',1;
IF EXISTS(SELECT 1 FROM CONTA.Poliza WHERE FKIdAnio_SIS=@year AND FKIdTipoPoliza_SIS=@type AND ClavePoliza=@key1)
 THROW 51000,'Se devolvió una clave ocupada.',1;
IF @key1=N'13' THROW 51000,'No se omitió la clave duplicada.',1;
EXEC @code=CONTA.SP_CREATE_ClavePoliza @year,@month,@type,1,@key2 OUTPUT,@error OUTPUT;
IF @code<>0 OR @key1=@key2 THROW 51000,'Las reservas sucesivas no son distintas.',1;
IF @@TRANCOUNT<>@depth THROW 51000,'Se alteró la propiedad de la transacción exterior.',1;
SELECT N'PASS: clave ocupada omitida y dos reservas distintas' Resultado,@key1 Clave1,@key2 Clave2;
ROLLBACK;
PRINT 'PASS: contador de prueba revertido';
