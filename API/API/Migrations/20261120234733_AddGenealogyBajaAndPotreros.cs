using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace API.Migrations
{
    /// <inheritdoc />
    public partial class AddGenealogyBajaAndPotreros : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "ix_registros_salud_animal_id",
                table: "registros_salud");

            migrationBuilder.DropIndex(
                name: "ix_registros_reproductivos_animal_id",
                table: "registros_reproductivos");

            migrationBuilder.DropIndex(
                name: "ix_produccion_leche_animal_id",
                table: "produccion_leche");

            migrationBuilder.DropIndex(
                name: "ix_pesajes_animal_id",
                table: "pesajes");

            migrationBuilder.DropIndex(
                name: "ix_auditoria_logs_usuario_app_id",
                table: "auditoria_logs");

            migrationBuilder.AlterColumn<decimal>(
                name: "dosis_aplicada",
                table: "tratamientos",
                type: "numeric(10,2)",
                precision: 10,
                scale: 2,
                nullable: false,
                oldClrType: typeof(decimal),
                oldType: "numeric");

            migrationBuilder.AlterColumn<decimal>(
                name: "volumen_litros",
                table: "produccion_leche",
                type: "numeric(10,2)",
                precision: 10,
                scale: 2,
                nullable: false,
                oldClrType: typeof(decimal),
                oldType: "numeric");

            migrationBuilder.AlterColumn<decimal>(
                name: "peso_kg",
                table: "pesajes",
                type: "numeric(10,2)",
                precision: 10,
                scale: 2,
                nullable: false,
                oldClrType: typeof(decimal),
                oldType: "numeric");

            migrationBuilder.AddColumn<DateTime>(
                name: "fecha_baja",
                table: "animales",
                type: "timestamp without time zone",
                nullable: true);

            migrationBuilder.AddColumn<Guid>(
                name: "madre_id",
                table: "animales",
                type: "uuid",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "motivo_baja",
                table: "animales",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<Guid>(
                name: "padre_id",
                table: "animales",
                type: "uuid",
                nullable: true);

            migrationBuilder.CreateTable(
                name: "potreros",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    finca_id = table.Column<Guid>(type: "uuid", nullable: false),
                    nombre = table.Column<string>(type: "text", nullable: false),
                    variedad_pasto = table.Column<string>(type: "text", nullable: false),
                    area_manzanas = table.Column<decimal>(type: "numeric(10,2)", precision: 10, scale: 2, nullable: false),
                    capacidad_ugm_por_mz = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: false),
                    estado_rotacion = table.Column<string>(type: "text", nullable: false),
                    fecha_ultimo_cambio_estado = table.Column<DateTime>(type: "timestamp without time zone", nullable: false),
                    dias_descanso_objetivo = table.Column<int>(type: "integer", nullable: false),
                    observaciones = table.Column<string>(type: "text", nullable: true),
                    created_at = table.Column<DateTime>(type: "timestamp without time zone", nullable: false),
                    updated_at = table.Column<DateTime>(type: "timestamp without time zone", nullable: true),
                    is_deleted = table.Column<bool>(type: "boolean", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_potreros", x => x.id);
                    table.ForeignKey(
                        name: "fk_potreros_fincas_finca_id",
                        column: x => x.finca_id,
                        principalTable: "fincas",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "ix_registros_salud_animal_id_fecha_deteccion",
                table: "registros_salud",
                columns: new[] { "animal_id", "fecha_deteccion" });

            migrationBuilder.CreateIndex(
                name: "ix_registros_reproductivos_animal_id_tipo_evento_fecha_evento",
                table: "registros_reproductivos",
                columns: new[] { "animal_id", "tipo_evento", "fecha_evento" });

            migrationBuilder.CreateIndex(
                name: "ix_produccion_leche_animal_id_fecha",
                table: "produccion_leche",
                columns: new[] { "animal_id", "fecha" });

            migrationBuilder.CreateIndex(
                name: "ix_produccion_leche_fecha_jornada",
                table: "produccion_leche",
                columns: new[] { "fecha", "jornada" });

            migrationBuilder.CreateIndex(
                name: "ix_pesajes_animal_id_fecha_pesaje",
                table: "pesajes",
                columns: new[] { "animal_id", "fecha_pesaje" });

            migrationBuilder.CreateIndex(
                name: "ix_auditoria_logs_usuario_app_id_fecha_sincronizacion",
                table: "auditoria_logs",
                columns: new[] { "usuario_app_id", "fecha_sincronizacion" });

            migrationBuilder.CreateIndex(
                name: "ix_animales_finca_id_identificacion",
                table: "animales",
                columns: new[] { "finca_id", "identificacion" });

            migrationBuilder.CreateIndex(
                name: "ix_animales_finca_id_is_deleted",
                table: "animales",
                columns: new[] { "finca_id", "is_deleted" });

            migrationBuilder.CreateIndex(
                name: "ix_animales_madre_id",
                table: "animales",
                column: "madre_id");

            migrationBuilder.CreateIndex(
                name: "ix_animales_padre_id",
                table: "animales",
                column: "padre_id");

            migrationBuilder.CreateIndex(
                name: "ix_potreros_finca_id_is_deleted",
                table: "potreros",
                columns: new[] { "finca_id", "is_deleted" });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "potreros");

            migrationBuilder.DropIndex(
                name: "ix_registros_salud_animal_id_fecha_deteccion",
                table: "registros_salud");

            migrationBuilder.DropIndex(
                name: "ix_registros_reproductivos_animal_id_tipo_evento_fecha_evento",
                table: "registros_reproductivos");

            migrationBuilder.DropIndex(
                name: "ix_produccion_leche_animal_id_fecha",
                table: "produccion_leche");

            migrationBuilder.DropIndex(
                name: "ix_produccion_leche_fecha_jornada",
                table: "produccion_leche");

            migrationBuilder.DropIndex(
                name: "ix_pesajes_animal_id_fecha_pesaje",
                table: "pesajes");

            migrationBuilder.DropIndex(
                name: "ix_auditoria_logs_usuario_app_id_fecha_sincronizacion",
                table: "auditoria_logs");

            migrationBuilder.DropIndex(
                name: "ix_animales_finca_id_identificacion",
                table: "animales");

            migrationBuilder.DropIndex(
                name: "ix_animales_finca_id_is_deleted",
                table: "animales");

            migrationBuilder.DropIndex(
                name: "ix_animales_madre_id",
                table: "animales");

            migrationBuilder.DropIndex(
                name: "ix_animales_padre_id",
                table: "animales");

            migrationBuilder.DropColumn(
                name: "fecha_baja",
                table: "animales");

            migrationBuilder.DropColumn(
                name: "madre_id",
                table: "animales");

            migrationBuilder.DropColumn(
                name: "motivo_baja",
                table: "animales");

            migrationBuilder.DropColumn(
                name: "padre_id",
                table: "animales");

            migrationBuilder.AlterColumn<decimal>(
                name: "dosis_aplicada",
                table: "tratamientos",
                type: "numeric",
                nullable: false,
                oldClrType: typeof(decimal),
                oldType: "numeric(10,2)",
                oldPrecision: 10,
                oldScale: 2);

            migrationBuilder.AlterColumn<decimal>(
                name: "volumen_litros",
                table: "produccion_leche",
                type: "numeric",
                nullable: false,
                oldClrType: typeof(decimal),
                oldType: "numeric(10,2)",
                oldPrecision: 10,
                oldScale: 2);

            migrationBuilder.AlterColumn<decimal>(
                name: "peso_kg",
                table: "pesajes",
                type: "numeric",
                nullable: false,
                oldClrType: typeof(decimal),
                oldType: "numeric(10,2)",
                oldPrecision: 10,
                oldScale: 2);

            migrationBuilder.CreateIndex(
                name: "ix_registros_salud_animal_id",
                table: "registros_salud",
                column: "animal_id");

            migrationBuilder.CreateIndex(
                name: "ix_registros_reproductivos_animal_id",
                table: "registros_reproductivos",
                column: "animal_id");

            migrationBuilder.CreateIndex(
                name: "ix_produccion_leche_animal_id",
                table: "produccion_leche",
                column: "animal_id");

            migrationBuilder.CreateIndex(
                name: "ix_pesajes_animal_id",
                table: "pesajes",
                column: "animal_id");

            migrationBuilder.CreateIndex(
                name: "ix_auditoria_logs_usuario_app_id",
                table: "auditoria_logs",
                column: "usuario_app_id");
        }
    }
}
