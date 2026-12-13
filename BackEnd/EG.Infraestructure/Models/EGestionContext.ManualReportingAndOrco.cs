// <manual> Complements EF Core Power Tools output for objects consumed by migrated services. </manual>
#nullable disable
using Microsoft.EntityFrameworkCore;

namespace EG.Infraestructure.Models;

public partial class EGestionContext
{
    public virtual DbSet<SaldoMensual> SaldoMensuales
    {
        get => SaldoMensuals;
        set => SaldoMensuals = value;
    }

    partial void OnModelCreatingPartial(ModelBuilder modelBuilder)
    {
        modelBuilder.Entity<Poliza>().ToTable("Poliza", "CONTA", table => table.UseSqlOutputClause(false));
        modelBuilder.Entity<Cheque>().Property(x => x.ReferenciaCobro).HasMaxLength(200);
        modelBuilder.Entity<Contrato1>().Property(x => x.FkidPolizaLiberacionConta).HasColumnName("FKIdPolizaLiberacion_CONTA");
        // Protege ediciones concurrentes sin modificar el esquema generado.
        modelBuilder.Entity<Almacen>().Property(movement => movement.Cantidad).IsConcurrencyToken();
        modelBuilder.Entity<Almacen>().Property(movement => movement.FechaModificacion).IsConcurrencyToken();
        modelBuilder.Entity<IngresoClcFacturaReadModel>().HasNoKey().ToSqlQuery("""
            SELECT v.PKIdCLCFactura AS PkidClcfactura, v.FKIdEmpresa_SIS AS FkidEmpresaSis,
                v.EmpresaNombre, v.FKIdCLC_PRES AS FkidClcPres, v.NumCLC AS NumClc,
                v.FKIdFactura_PRES AS FkidFacturaPres, v.NumFactura,
                v.FKIdFacturaDetalle_PRES AS FkidFacturaDetallePres, v.FKIdPartida_CONTA AS FkidPartidaConta,
                v.PartidaClave, v.PartidaDescripcion, v.MontoAplicado, v.Observaciones, v.Activo,
                v.FechaCreacion, v.UsuarioCreacion, v.FechaModificacion, v.UsuarioModificacion,
                i.FKIdAnio_SIS AS FkIdAnioSis, c.FKIdIngresoAutorizado_PRES AS FkIdIngresoAutorizado,
                c.Fecha, v.MontoAplicado AS Total
            FROM PRES.Vw_CLCFactura v
            INNER JOIN PRES.CLCFactura c ON c.PKIdCLCFactura=v.PKIdCLCFactura
            INNER JOIN PRES.Vw_IngresoAutorizado i ON i.PKIdIngresoAutorizado=c.FKIdIngresoAutorizado_PRES
                AND i.Activo=1
            """);
        modelBuilder.Entity<IngresoClcFacturaReadModel>().Property(e => e.MontoAplicado).HasPrecision(20, 4);
        modelBuilder.Entity<IngresoClcFacturaReadModel>().Property(e => e.Total).HasPrecision(20, 4);
        modelBuilder.Entity<Empresa>(entity =>
        {
            entity.Property(e => e.PkidEmpresa).ValueGeneratedOnAdd();
        });

        modelBuilder.Entity<Nivel1>(entity =>
        {
            entity.HasOne(d => d.FkidUniversoNomNavigation)
                .WithMany()
                .HasForeignKey(d => d.FkidUniversoNom)
                .HasConstraintName("FK_NOM_Nivel_Universo");
        });

        modelBuilder.Entity<Puesto>(entity =>
        {
            entity.HasOne(d => d.FkidPuestoPadreNomNavigation)
                .WithMany()
                .HasForeignKey(d => d.FkidPuestoPadreNom)
                .HasConstraintName("FK_NOM_Puesto_Padre");

            entity.HasOne(d => d.FkidNivelNomNavigation)
                .WithMany()
                .HasForeignKey(d => d.FkidNivelNom)
                .HasConstraintName("FK_NOM_Puesto_Nivel");

            entity.HasOne(d => d.FkidClasePuestoNomNavigation)
                .WithMany()
                .HasForeignKey(d => d.FkidClasePuestoNom)
                .HasConstraintName("FK_NOM_Puesto_ClasePuesto");
        });

        modelBuilder.Entity<ConceptoFijo>(entity =>
        {
            entity.HasOne(d => d.FkidEmpresaSisNavigation)
                .WithMany()
                .HasForeignKey(d => d.FkidEmpresaSis)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK_NOM_ConceptoFijo_EmpresaNomina");

            entity.HasOne(d => d.FkidConceptoNomNavigation)
                .WithMany()
                .HasForeignKey(d => d.FkidConceptoNom)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK_NOM_ConceptoFijo_Concepto");

            entity.HasOne(d => d.FkidPuestoNomNavigation)
                .WithMany()
                .HasForeignKey(d => d.FkidPuestoNom)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK_NOM_ConceptoFijo_Puesto");
        });

        modelBuilder.Entity<ConceptoProporcional>(entity =>
        {
            entity.HasOne(d => d.FkidEmpresaSisNavigation)
                .WithMany()
                .HasForeignKey(d => d.FkidEmpresaSis)
                .HasConstraintName("FK_NOM_ConceptoProporcional_EmpresaNomina");

            entity.HasOne(d => d.FkidPuestoNomNavigation)
                .WithMany()
                .HasForeignKey(d => d.FkidPuestoNom)
                .HasConstraintName("FK_NOM_ConceptoProporcional_Puesto");

            entity.HasOne(d => d.FkidConceptoNomNavigation)
                .WithMany()
                .HasForeignKey(d => d.FkidConceptoNom)
                .HasConstraintName("FK_NOM_ConceptoProporcional_Concepto");
        });

        modelBuilder.Entity<ConceptoTabular>(entity =>
        {
            entity.HasOne(d => d.FkidEmpresaSisNavigation)
                .WithMany()
                .HasForeignKey(d => d.FkidEmpresaSis)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK_NOM_ConceptoTabular_EmpresaNomina");

            entity.HasOne(d => d.FkidConceptoNomNavigation)
                .WithMany()
                .HasForeignKey(d => d.FkidConceptoNom)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK_NOM_ConceptoTabular_Concepto");

            entity.HasOne(d => d.FkidPuestoNomNavigation)
                .WithMany()
                .HasForeignKey(d => d.FkidPuestoNom)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK_NOM_ConceptoTabular_Puesto");
        });

        modelBuilder.Entity<SaldoMensual>(entity =>
        {
            entity.HasOne(d => d.FkidAnioSisNavigation)
                .WithMany()
                .HasForeignKey(d => d.FkidAnioSis)
                .OnDelete(DeleteBehavior.ClientSetNull);

            entity.HasOne(d => d.FkidCuentaContableNavigation)
                .WithMany()
                .HasForeignKey(d => d.FkidCuentaContable)
                .OnDelete(DeleteBehavior.ClientSetNull);

            entity.HasOne(d => d.UsuarioCreacionNavigation)
                .WithMany()
                .HasForeignKey(d => d.UsuarioCreacion)
                .OnDelete(DeleteBehavior.ClientSetNull);

            entity.HasOne(d => d.UsuarioModificacionNavigation)
                .WithMany()
                .HasForeignKey(d => d.UsuarioModificacion);
        });

        ConfigureRowVersion<Poliza>(modelBuilder);
        ConfigureRowVersion<Requisicion>(modelBuilder);
        ConfigureRowVersion<EgresoAutorizado>(modelBuilder);
        ConfigureRowVersion<EgresoProyectado>(modelBuilder);
        ConfigureRowVersion<OrdenCompra>(modelBuilder);
        ConfigureRowVersion<Factura>(modelBuilder);
        ConfigureRowVersion<Cheque>(modelBuilder);

        modelBuilder.Entity<CuentaContable>(entity =>
        {
            entity.Property(e => e.ClaveOrdNormalizada)
                .HasComputedColumnSql("(replace([ClaveOrd],N' ',N''))", stored: true);
        });

    }

    private static void ConfigureRowVersion<TEntity>(ModelBuilder modelBuilder)
        where TEntity : class
    {
        modelBuilder.Entity<TEntity>()
            .Property<byte[]>("RowVersion")
            .IsRowVersion()
            .IsConcurrencyToken();
    }
}
