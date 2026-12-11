using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace API.Migrations
{
    /// <inheritdoc />
    public partial class DatabaseHardeningChecksPartialUniqueAndFk : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropForeignKey(
                name: "fk_auditoria_logs_fincas_finca_id",
                table: "auditoria_logs");

            migrationBuilder.DropForeignKey(
                name: "fk_auditoria_logs_usuarios_app_usuario_app_id",
                table: "auditoria_logs");

            migrationBuilder.DropIndex(
                name: "ix_usuarios_web_email",
                table: "usuarios_web");

            migrationBuilder.DropIndex(
                name: "ix_usuarios_app_telefono",
                table: "usuarios_app");

            migrationBuilder.DropIndex(
                name: "ix_animales_finca_id_identificacion",
                table: "animales");

            migrationBuilder.CreateIndex(
                name: "ix_usuarios_web_email",
                table: "usuarios_web",
                column: "email",
                unique: true,
                filter: "is_deleted = false");

            migrationBuilder.CreateIndex(
                name: "ix_usuarios_app_telefono",
                table: "usuarios_app",
                column: "telefono",
                unique: true,
                filter: "is_deleted = false");

            migrationBuilder.AddCheckConstraint(
                name: "ck_tratamientos_dosis_no_negativa",
                table: "tratamientos",
                sql: "dosis_aplicada >= 0");

            migrationBuilder.AddCheckConstraint(
                name: "ck_produccion_jornada_valida",
                table: "produccion_leche",
                sql: "jornada IN (1, 2)");

            migrationBuilder.AddCheckConstraint(
                name: "ck_produccion_volumen_positivo",
                table: "produccion_leche",
                sql: "volumen_litros > 0");

            migrationBuilder.CreateIndex(
                name: "ix_potreros_finca_id_nombre",
                table: "potreros",
                columns: new[] { "finca_id", "nombre" },
                unique: true,
                filter: "is_deleted = false");

            migrationBuilder.AddCheckConstraint(
                name: "ck_potreros_area_positiva",
                table: "potreros",
                sql: "area_manzanas > 0");

            migrationBuilder.AddCheckConstraint(
                name: "ck_potreros_capacidad_positiva",
                table: "potreros",
                sql: "capacidad_ugm_por_mz > 0");

            migrationBuilder.AddCheckConstraint(
                name: "ck_potreros_dias_descanso_positivo",
                table: "potreros",
                sql: "dias_descanso_objetivo > 0");

            migrationBuilder.CreateIndex(
                name: "ix_pesajes_animal_id_fecha_pesaje_created_at",
                table: "pesajes",
                columns: new[] { "animal_id", "fecha_pesaje", "created_at" },
                filter: "is_deleted = false");

            migrationBuilder.AddCheckConstraint(
                name: "ck_pesajes_peso_positivo",
                table: "pesajes",
                sql: "peso_kg > 0");

            migrationBuilder.AddCheckConstraint(
                name: "ck_medicamentos_dias_retiro_rango",
                table: "medicamentos",
                sql: "dias_retiro_leche >= 0 AND dias_retiro_leche <= 365");

            migrationBuilder.AddCheckConstraint(
                name: "ck_fincas_latitud_valida",
                table: "fincas",
                sql: "latitud >= -90 AND latitud <= 90");

            migrationBuilder.AddCheckConstraint(
                name: "ck_fincas_longitud_valida",
                table: "fincas",
                sql: "longitud >= -180 AND longitud <= 180");

            migrationBuilder.CreateIndex(
                name: "ix_auditoria_logs_tipo_entidad_fecha_sincronizacion",
                table: "auditoria_logs",
                columns: new[] { "tipo_entidad", "fecha_sincronizacion" });

            migrationBuilder.CreateIndex(
                name: "ix_animales_created_at",
                table: "animales",
                column: "created_at",
                filter: "is_deleted = false");

            migrationBuilder.CreateIndex(
                name: "ix_animales_finca_id_identificacion",
                table: "animales",
                columns: new[] { "finca_id", "identificacion" },
                unique: true,
                filter: "is_deleted = false");

            migrationBuilder.AddCheckConstraint(
                name: "ck_animales_estado_valido",
                table: "animales",
                sql: "estado IN (1, 2, 3)");

            migrationBuilder.AddCheckConstraint(
                name: "ck_animales_madre_distinta",
                table: "animales",
                sql: "madre_id IS NULL OR madre_id <> id");

            migrationBuilder.AddCheckConstraint(
                name: "ck_animales_padre_distinto",
                table: "animales",
                sql: "padre_id IS NULL OR padre_id <> id");

            migrationBuilder.AddCheckConstraint(
                name: "ck_animales_sexo_valido",
                table: "animales",
                sql: "sexo IN (1, 2)");

            migrationBuilder.AddForeignKey(
                name: "fk_animales_animales_madre_id",
                table: "animales",
                column: "madre_id",
                principalTable: "animales",
                principalColumn: "id",
                onDelete: ReferentialAction.SetNull);

            migrationBuilder.AddForeignKey(
                name: "fk_animales_animales_padre_id",
                table: "animales",
                column: "padre_id",
                principalTable: "animales",
                principalColumn: "id",
                onDelete: ReferentialAction.SetNull);

            migrationBuilder.AddForeignKey(
                name: "fk_auditoria_logs_fincas_finca_id",
                table: "auditoria_logs",
                column: "finca_id",
                principalTable: "fincas",
                principalColumn: "id",
                onDelete: ReferentialAction.SetNull);

            migrationBuilder.AddForeignKey(
                name: "fk_auditoria_logs_usuarios_app_usuario_app_id",
                table: "auditoria_logs",
                column: "usuario_app_id",
                principalTable: "usuarios_app",
                principalColumn: "id",
                onDelete: ReferentialAction.Restrict);

            migrationBuilder.AddForeignKey(
                name: "fk_registros_reproductivos_animales_toro_id",
                table: "registros_reproductivos",
                column: "toro_id",
                principalTable: "animales",
                principalColumn: "id",
                onDelete: ReferentialAction.SetNull);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropForeignKey(
                name: "fk_animales_animales_madre_id",
                table: "animales");

            migrationBuilder.DropForeignKey(
                name: "fk_animales_animales_padre_id",
                table: "animales");

            migrationBuilder.DropForeignKey(
                name: "fk_auditoria_logs_fincas_finca_id",
                table: "auditoria_logs");

            migrationBuilder.DropForeignKey(
                name: "fk_auditoria_logs_usuarios_app_usuario_app_id",
                table: "auditoria_logs");

            migrationBuilder.DropForeignKey(
                name: "fk_registros_reproductivos_animales_toro_id",
                table: "registros_reproductivos");

            migrationBuilder.DropIndex(
                name: "ix_usuarios_web_email",
                table: "usuarios_web");

            migrationBuilder.DropIndex(
                name: "ix_usuarios_app_telefono",
                table: "usuarios_app");

            migrationBuilder.DropCheckConstraint(
                name: "ck_tratamientos_dosis_no_negativa",
                table: "tratamientos");

            migrationBuilder.DropCheckConstraint(
                name: "ck_produccion_jornada_valida",
                table: "produccion_leche");

            migrationBuilder.DropCheckConstraint(
                name: "ck_produccion_volumen_positivo",
                table: "produccion_leche");

            migrationBuilder.DropIndex(
                name: "ix_potreros_finca_id_nombre",
                table: "potreros");

            migrationBuilder.DropCheckConstraint(
                name: "ck_potreros_area_positiva",
                table: "potreros");

            migrationBuilder.DropCheckConstraint(
                name: "ck_potreros_capacidad_positiva",
                table: "potreros");

            migrationBuilder.DropCheckConstraint(
                name: "ck_potreros_dias_descanso_positivo",
                table: "potreros");

            migrationBuilder.DropIndex(
                name: "ix_pesajes_animal_id_fecha_pesaje_created_at",
                table: "pesajes");

            migrationBuilder.DropCheckConstraint(
                name: "ck_pesajes_peso_positivo",
                table: "pesajes");

            migrationBuilder.DropCheckConstraint(
                name: "ck_medicamentos_dias_retiro_rango",
                table: "medicamentos");

            migrationBuilder.DropCheckConstraint(
                name: "ck_fincas_latitud_valida",
                table: "fincas");

            migrationBuilder.DropCheckConstraint(
                name: "ck_fincas_longitud_valida",
                table: "fincas");

            migrationBuilder.DropIndex(
                name: "ix_auditoria_logs_tipo_entidad_fecha_sincronizacion",
                table: "auditoria_logs");

            migrationBuilder.DropIndex(
                name: "ix_animales_created_at",
                table: "animales");

            migrationBuilder.DropIndex(
                name: "ix_animales_finca_id_identificacion",
                table: "animales");

            migrationBuilder.DropCheckConstraint(
                name: "ck_animales_estado_valido",
                table: "animales");

            migrationBuilder.DropCheckConstraint(
                name: "ck_animales_madre_distinta",
                table: "animales");

            migrationBuilder.DropCheckConstraint(
                name: "ck_animales_padre_distinto",
                table: "animales");

            migrationBuilder.DropCheckConstraint(
                name: "ck_animales_sexo_valido",
                table: "animales");

            migrationBuilder.CreateIndex(
                name: "ix_usuarios_web_email",
                table: "usuarios_web",
                column: "email",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "ix_usuarios_app_telefono",
                table: "usuarios_app",
                column: "telefono",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "ix_animales_finca_id_identificacion",
                table: "animales",
                columns: new[] { "finca_id", "identificacion" });

            migrationBuilder.AddForeignKey(
                name: "fk_auditoria_logs_fincas_finca_id",
                table: "auditoria_logs",
                column: "finca_id",
                principalTable: "fincas",
                principalColumn: "id");

            migrationBuilder.AddForeignKey(
                name: "fk_auditoria_logs_usuarios_app_usuario_app_id",
                table: "auditoria_logs",
                column: "usuario_app_id",
                principalTable: "usuarios_app",
                principalColumn: "id",
                onDelete: ReferentialAction.Cascade);
        }
    }
}
