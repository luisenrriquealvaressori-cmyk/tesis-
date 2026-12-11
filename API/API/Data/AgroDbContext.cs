using System.Threading;
using System.Threading.Tasks;
using System.Linq;
using System;
using API.Models;
using Microsoft.EntityFrameworkCore;

namespace API.Data
{
    public class AgroDbContext : DbContext
    {
        public AgroDbContext(DbContextOptions<AgroDbContext> options) : base(options) { }

        // BLOQUE A
        public DbSet<Departamento> Departamentos { get; set; }
        public DbSet<Municipio> Municipios { get; set; }
        public DbSet<Comarca> Comarcas { get; set; }
        public DbSet<Raza> Razas { get; set; }
        public DbSet<Enfermedad> Enfermedades { get; set; }
        public DbSet<Sintoma> Sintomas { get; set; }
        public DbSet<Medicamento> Medicamentos { get; set; }
        public DbSet<EnfermedadSintoma> EnfermedadSintomas { get; set; }
        public DbSet<EnfermedadMedicamento> EnfermedadMedicamentos { get; set; }

        // BLOQUE A: Usuarios Web (Supervisores/Admins)
        public DbSet<UsuarioWeb> UsuariosWeb { get; set; }

        // BLOQUE B
        public DbSet<UsuarioApp> UsuariosApp { get; set; }
        public DbSet<Finca> Fincas { get; set; }
        public DbSet<Animal> Animales { get; set; }
        public DbSet<ProduccionLeche> ProduccionLeche { get; set; }
        public DbSet<RegistroSalud> RegistrosSalud { get; set; }
        public DbSet<RegistroSaludSintoma> RegistroSaludSintomas { get; set; }
        public DbSet<Tratamiento> Tratamientos { get; set; }
        public DbSet<RegistroReproductivo> RegistrosReproductivos { get; set; }
        public DbSet<Pesaje> Pesajes { get; set; }
        public DbSet<Potrero> Potreros { get; set; }
        public DbSet<AuditoriaSync> AuditoriaLogs { get; set; }

        protected override void OnModelCreating(ModelBuilder modelBuilder)
        {
            base.OnModelCreating(modelBuilder);

            // ----------------------------------------------------------------
            // NOMBRES DE TABLAS Y RESTRICCIONES CHECK DE INTEGRIDAD DE DOMINIO
            // ----------------------------------------------------------------
            modelBuilder.Entity<RegistroReproductivo>().ToTable("registros_reproductivos");
            modelBuilder.Entity<Pesaje>().ToTable("pesajes", t =>
            {
                t.HasCheckConstraint("ck_pesajes_peso_positivo", "peso_kg > 0");
            });
            modelBuilder.Entity<Potrero>().ToTable("potreros", t =>
            {
                t.HasCheckConstraint("ck_potreros_area_positiva", "area_manzanas > 0");
                t.HasCheckConstraint("ck_potreros_capacidad_positiva", "capacidad_ugm_por_mz > 0");
                t.HasCheckConstraint("ck_potreros_dias_descanso_positivo", "dias_descanso_objetivo > 0");
            });
            modelBuilder.Entity<Departamento>().ToTable("departamentos");
            modelBuilder.Entity<Municipio>().ToTable("municipios");
            modelBuilder.Entity<Comarca>().ToTable("comarcas");
            modelBuilder.Entity<Raza>().ToTable("razas_bovinas");
            modelBuilder.Entity<Enfermedad>().ToTable("enfermedades");
            modelBuilder.Entity<Sintoma>().ToTable("sintomas");
            modelBuilder.Entity<Medicamento>().ToTable("medicamentos", t =>
            {
                t.HasCheckConstraint("ck_medicamentos_dias_retiro_rango", "dias_retiro_leche >= 0 AND dias_retiro_leche <= 365");
            });
            modelBuilder.Entity<EnfermedadSintoma>().ToTable("enfermedad_sintoma");
            modelBuilder.Entity<EnfermedadMedicamento>().ToTable("enfermedad_medicamento");

            modelBuilder.Entity<ProduccionLeche>().ToTable(t =>
            {
                t.HasCheckConstraint("ck_produccion_volumen_positivo", "volumen_litros > 0");
                t.HasCheckConstraint("ck_produccion_jornada_valida", "jornada IN (1, 2)");
            });
            modelBuilder.Entity<Tratamiento>().ToTable(t =>
            {
                t.HasCheckConstraint("ck_tratamientos_dosis_no_negativa", "dosis_aplicada >= 0");
            });
            modelBuilder.Entity<Animal>().ToTable(t =>
            {
                t.HasCheckConstraint("ck_animales_sexo_valido", "sexo IN (1, 2)");
                t.HasCheckConstraint("ck_animales_estado_valido", "estado IN (1, 2, 3)");
                t.HasCheckConstraint("ck_animales_madre_distinta", "madre_id IS NULL OR madre_id <> id");
                t.HasCheckConstraint("ck_animales_padre_distinto", "padre_id IS NULL OR padre_id <> id");
            });
            modelBuilder.Entity<Finca>().ToTable(t =>
            {
                t.HasCheckConstraint("ck_fincas_latitud_valida", "latitud >= -90 AND latitud <= 90");
                t.HasCheckConstraint("ck_fincas_longitud_valida", "longitud >= -180 AND longitud <= 180");
            });

            // ----------------------------------------------------------------
            // RELACIONES M:N (Catálogos)
            // ----------------------------------------------------------------
            modelBuilder.Entity<EnfermedadSintoma>()
                .HasKey(es => new { es.EnfermedadId, es.SintomaId });

            modelBuilder.Entity<EnfermedadMedicamento>()
                .HasKey(em => new { em.EnfermedadId, em.MedicamentoId });

            // ----------------------------------------------------------------
            // RELACIÓN M:N: RegistroSaludSintoma
            // ----------------------------------------------------------------
            modelBuilder.Entity<RegistroSaludSintoma>()
                .HasKey(rss => new { rss.RegistroSaludId, rss.SintomaId });

            modelBuilder.Entity<RegistroSaludSintoma>()
                .HasOne(rss => rss.RegistroSalud)
                .WithMany(rs => rs.SintomasPresentados)
                .HasForeignKey(rss => rss.RegistroSaludId)
                .OnDelete(DeleteBehavior.Cascade);

            modelBuilder.Entity<RegistroSaludSintoma>()
                .HasOne(rss => rss.Sintoma)
                .WithMany()
                .HasForeignKey(rss => rss.SintomaId)
                .OnDelete(DeleteBehavior.Restrict);

            // ----------------------------------------------------------------
            // TRATAMIENTOS
            // ----------------------------------------------------------------
            modelBuilder.Entity<Tratamiento>()
                .HasOne(t => t.RegistroSalud)
                .WithMany(rs => rs.Tratamientos)
                .HasForeignKey(t => t.RegistroSaludId)
                .OnDelete(DeleteBehavior.Cascade);

            modelBuilder.Entity<Tratamiento>()
                .HasOne(t => t.Medicamento)
                .WithMany()
                .HasForeignKey(t => t.MedicamentoId)
                .OnDelete(DeleteBehavior.Restrict);

            // ----------------------------------------------------------------
            // CORRECCIONES AUDITORÍA: Catálogos no deben destruir datos operativos
            // HALLAZGO #1: Eliminar Enfermedad NO debe borrar historial médico
            // ----------------------------------------------------------------
            modelBuilder.Entity<RegistroSalud>()
                .HasOne(rs => rs.Enfermedad)
                .WithMany()
                .HasForeignKey(rs => rs.EnfermedadId)
                .OnDelete(DeleteBehavior.Restrict);

            // HALLAZGO #2: Eliminar Raza NO debe borrar animales
            modelBuilder.Entity<Animal>()
                .HasOne(a => a.Raza)
                .WithMany()
                .HasForeignKey(a => a.RazaId)
                .OnDelete(DeleteBehavior.Restrict);

            // HALLAZGO #3: Eliminar Municipio NO debe borrar fincas
            modelBuilder.Entity<Finca>()
                .HasOne(f => f.Municipio)
                .WithMany()
                .HasForeignKey(f => f.MunicipioId)
                .OnDelete(DeleteBehavior.Restrict);

            // HALLAZGO #4: Eliminar Municipio NO debe borrar usuarios
            modelBuilder.Entity<UsuarioApp>()
                .HasOne(u => u.Municipio)
                .WithMany()
                .HasForeignKey(u => u.MunicipioId)
                .OnDelete(DeleteBehavior.Restrict);

            // ----------------------------------------------------------------
            // ÍNDICES DE RENDIMIENTO, UNICIDAD PARCIAL Y CLAVES FORÁNEAS
            // ----------------------------------------------------------------
            modelBuilder.Entity<UsuarioApp>()
                .HasIndex(u => u.Telefono)
                .IsUnique()
                .HasFilter("is_deleted = false");

            // Email de usuarios web único entre cuentas activas (permite reactivar/reutilizar tras soft-delete)
            modelBuilder.Entity<UsuarioWeb>()
                .HasIndex(u => u.Email)
                .IsUnique()
                .HasFilter("is_deleted = false");

            // Consultas veterinarias y sanitarias
            modelBuilder.Entity<RegistroSalud>()
                .HasIndex(rs => new { rs.FechaDeteccion, rs.AnimalId });
            modelBuilder.Entity<RegistroSalud>()
                .HasIndex(rs => new { rs.AnimalId, rs.FechaDeteccion });

            // Censo y listado de hato ganadero (unicidad de arete activo por finca + FK genealógicas)
            modelBuilder.Entity<Animal>()
                .HasIndex(a => new { a.FincaId, a.Identificacion })
                .IsUnique()
                .HasFilter("is_deleted = false");
            modelBuilder.Entity<Animal>()
                .HasIndex(a => new { a.FincaId, a.IsDeleted });
            modelBuilder.Entity<Animal>()
                .HasIndex(a => a.CreatedAt)
                .HasFilter("is_deleted = false");
            modelBuilder.Entity<Animal>()
                .HasIndex(a => a.MadreId);
            modelBuilder.Entity<Animal>()
                .HasIndex(a => a.PadreId);
            modelBuilder.Entity<Animal>()
                .HasOne<Animal>()
                .WithMany()
                .HasForeignKey(a => a.MadreId)
                .OnDelete(DeleteBehavior.SetNull);
            modelBuilder.Entity<Animal>()
                .HasOne<Animal>()
                .WithMany()
                .HasForeignKey(a => a.PadreId)
                .OnDelete(DeleteBehavior.SetNull);

            // Potreros y rotación forrajera
            modelBuilder.Entity<Potrero>()
                .HasOne(p => p.Finca)
                .WithMany()
                .HasForeignKey(p => p.FincaId)
                .OnDelete(DeleteBehavior.Cascade);
            modelBuilder.Entity<Potrero>()
                .HasIndex(p => new { p.FincaId, p.IsDeleted });
            modelBuilder.Entity<Potrero>()
                .HasIndex(p => new { p.FincaId, p.Nombre })
                .IsUnique()
                .HasFilter("is_deleted = false");

            // Producción lechera y curvas de lactancia
            modelBuilder.Entity<ProduccionLeche>()
                .HasIndex(p => new { p.AnimalId, p.Fecha });
            modelBuilder.Entity<ProduccionLeche>()
                .HasIndex(p => new { p.Fecha, p.Jornada });

            // Pesajes y Ganancia Media Diaria (GDP)
            modelBuilder.Entity<Pesaje>()
                .HasIndex(p => new { p.AnimalId, p.FechaPesaje });
            modelBuilder.Entity<Pesaje>()
                .HasIndex(p => new { p.AnimalId, p.FechaPesaje, p.CreatedAt })
                .HasFilter("is_deleted = false");

            // Tratamientos por medicamento / registro sanitario
            modelBuilder.Entity<Tratamiento>()
                .HasIndex(t => new { t.MedicamentoId, t.RegistroSaludId });

            // Eventos reproductivos (Partos, Celos, Inseminaciones, Palpaciones)
            modelBuilder.Entity<RegistroReproductivo>()
                .HasIndex(r => new { r.AnimalId, r.TipoEvento, r.FechaEvento });
            modelBuilder.Entity<RegistroReproductivo>()
                .HasIndex(r => new { r.AnimalId, r.FechaEvento, r.CreatedAt });
            modelBuilder.Entity<RegistroReproductivo>()
                .HasIndex(r => r.ToroId);
            modelBuilder.Entity<RegistroReproductivo>()
                .HasOne<Animal>()
                .WithMany()
                .HasForeignKey(r => r.ToroId)
                .OnDelete(DeleteBehavior.SetNull);

            // Auditoría de sincronización móvil (protegida contra borrado en cascada)
            modelBuilder.Entity<AuditoriaSync>()
                .HasOne(a => a.UsuarioApp)
                .WithMany()
                .HasForeignKey(a => a.UsuarioAppId)
                .OnDelete(DeleteBehavior.Restrict);
            modelBuilder.Entity<AuditoriaSync>()
                .HasOne(a => a.Finca)
                .WithMany()
                .HasForeignKey(a => a.FincaId)
                .OnDelete(DeleteBehavior.SetNull);
            modelBuilder.Entity<AuditoriaSync>()
                .HasIndex(a => new { a.UsuarioAppId, a.FechaSincronizacion });
            modelBuilder.Entity<AuditoriaSync>()
                .HasIndex(a => a.FechaSincronizacion);
            modelBuilder.Entity<AuditoriaSync>()
                .HasIndex(a => new { a.FincaId, a.FechaSincronizacion });
            modelBuilder.Entity<AuditoriaSync>()
                .HasIndex(a => new { a.TipoEntidad, a.FechaSincronizacion });

            // ----------------------------------------------------------------
            // CONFIGURACIÓN DE TIPOS Y ESCALA NUMÉRICA (PostgreSQL numeric)
            // ----------------------------------------------------------------
            modelBuilder.Entity<ProduccionLeche>()
                .Property(p => p.VolumenLitros)
                .HasPrecision(10, 2);

            modelBuilder.Entity<Pesaje>()
                .Property(p => p.PesoKg)
                .HasPrecision(10, 2);

            modelBuilder.Entity<Tratamiento>()
                .Property(t => t.DosisAplicada)
                .HasPrecision(10, 2);

            modelBuilder.Entity<Potrero>()
                .Property(p => p.AreaManzanas)
                .HasPrecision(10, 2);

            modelBuilder.Entity<Potrero>()
                .Property(p => p.CapacidadUgmPorMz)
                .HasPrecision(6, 2);

            // ----------------------------------------------------------------
            // SOFT DELETE: Filtros globales para excluir registros eliminados
            // ----------------------------------------------------------------
            modelBuilder.Entity<UsuarioWeb>().HasQueryFilter(e => !e.IsDeleted);
            modelBuilder.Entity<UsuarioApp>().HasQueryFilter(e => !e.IsDeleted);
            modelBuilder.Entity<Finca>().HasQueryFilter(e => !e.IsDeleted);
            modelBuilder.Entity<Animal>().HasQueryFilter(e => !e.IsDeleted);
            modelBuilder.Entity<ProduccionLeche>().HasQueryFilter(e => !e.IsDeleted);
            modelBuilder.Entity<RegistroSalud>().HasQueryFilter(e => !e.IsDeleted);
            modelBuilder.Entity<RegistroSaludSintoma>().HasQueryFilter(e => e.RegistroSalud != null && !e.RegistroSalud.IsDeleted);
            modelBuilder.Entity<Tratamiento>().HasQueryFilter(e => e.RegistroSalud != null && !e.RegistroSalud.IsDeleted);
            modelBuilder.Entity<RegistroReproductivo>().HasQueryFilter(e => !e.IsDeleted);
            modelBuilder.Entity<Pesaje>().HasQueryFilter(e => !e.IsDeleted);
            modelBuilder.Entity<Potrero>().HasQueryFilter(e => !e.IsDeleted);
            modelBuilder.Entity<AuditoriaSync>().HasQueryFilter(e => e.UsuarioApp == null || !e.UsuarioApp.IsDeleted);
        }

        private void ApplyAuditTimestamps()
        {
            foreach (var entry in ChangeTracker.Entries<IAuditableEntity>())
            {
                if (entry.State == EntityState.Added)
                {
                    if (entry.Entity.CreatedAt == default)
                    {
                        entry.Entity.CreatedAt = DateTime.UtcNow;
                    }
                }
                else if (entry.State == EntityState.Modified)
                {
                    entry.Entity.UpdatedAt = DateTime.UtcNow;
                }
            }
        }

        public override int SaveChanges(bool acceptAllChangesOnSuccess)
        {
            ApplyAuditTimestamps();
            return base.SaveChanges(acceptAllChangesOnSuccess);
        }

        public override Task<int> SaveChangesAsync(bool acceptAllChangesOnSuccess, CancellationToken cancellationToken = default)
        {
            ApplyAuditTimestamps();
            return base.SaveChangesAsync(acceptAllChangesOnSuccess, cancellationToken);
        }
    }
}
