using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace API.Migrations
{
    /// <inheritdoc />
    public partial class OptimizeIndexesAuditAndReproUpdatedAt : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "ix_tratamientos_medicamento_id",
                table: "tratamientos");

            migrationBuilder.DropIndex(
                name: "ix_auditoria_logs_finca_id",
                table: "auditoria_logs");

            migrationBuilder.DropIndex(
                name: "ix_animales_finca_id",
                table: "animales");

            migrationBuilder.AddColumn<DateTime>(
                name: "updated_at",
                table: "registros_reproductivos",
                type: "timestamp without time zone",
                nullable: true);

            migrationBuilder.CreateIndex(
                name: "ix_tratamientos_medicamento_id_registro_salud_id",
                table: "tratamientos",
                columns: new[] { "medicamento_id", "registro_salud_id" });

            migrationBuilder.CreateIndex(
                name: "ix_registros_reproductivos_animal_id_fecha_evento_created_at",
                table: "registros_reproductivos",
                columns: new[] { "animal_id", "fecha_evento", "created_at" });

            migrationBuilder.CreateIndex(
                name: "ix_registros_reproductivos_toro_id",
                table: "registros_reproductivos",
                column: "toro_id");

            migrationBuilder.CreateIndex(
                name: "ix_auditoria_logs_fecha_sincronizacion",
                table: "auditoria_logs",
                column: "fecha_sincronizacion");

            migrationBuilder.CreateIndex(
                name: "ix_auditoria_logs_finca_id_fecha_sincronizacion",
                table: "auditoria_logs",
                columns: new[] { "finca_id", "fecha_sincronizacion" });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "ix_tratamientos_medicamento_id_registro_salud_id",
                table: "tratamientos");

            migrationBuilder.DropIndex(
                name: "ix_registros_reproductivos_animal_id_fecha_evento_created_at",
                table: "registros_reproductivos");

            migrationBuilder.DropIndex(
                name: "ix_registros_reproductivos_toro_id",
                table: "registros_reproductivos");

            migrationBuilder.DropIndex(
                name: "ix_auditoria_logs_fecha_sincronizacion",
                table: "auditoria_logs");

            migrationBuilder.DropIndex(
                name: "ix_auditoria_logs_finca_id_fecha_sincronizacion",
                table: "auditoria_logs");

            migrationBuilder.DropColumn(
                name: "updated_at",
                table: "registros_reproductivos");

            migrationBuilder.CreateIndex(
                name: "ix_tratamientos_medicamento_id",
                table: "tratamientos",
                column: "medicamento_id");

            migrationBuilder.CreateIndex(
                name: "ix_auditoria_logs_finca_id",
                table: "auditoria_logs",
                column: "finca_id");

            migrationBuilder.CreateIndex(
                name: "ix_animales_finca_id",
                table: "animales",
                column: "finca_id");
        }
    }
}
