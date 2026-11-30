import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../core/app_theme.dart';
import '../../../core/utils/excel_parser.dart';
import '../../../widgets/app_alert.dart';
import '../../../widgets/app_button.dart';
import '../../../widgets/app_confirm_dialog.dart';
import '../../../widgets/app_empty_state.dart';
import '../../../widgets/app_status_badge.dart';
import '../providers/project_form_provider.dart';
import 'dialogs/partida_form_dialog.dart';
import 'project_partida_card.dart';

/// Paso 2: Lista limpia de partidas con creación/edición mediante diálogo.
class ProjectBudgetStep extends StatelessWidget {
  final NumberFormat formatter;

  const ProjectBudgetStep({super.key, required this.formatter});

  Future<void> _openPartidaDialog(
    BuildContext context,
    ProjectFormProvider provider, {
    int? editIndex,
  }) async {
    final initial = editIndex != null ? provider.partidas[editIndex] : null;
    final result = await PartidaFormDialog.show(
      context,
      initialPartida: initial,
      formatter: formatter,
    );

    if (result != null) {
      provider.savePartidaData(result, editIndex: editIndex);
      if (context.mounted) {
        AppAlert.showToast(
          context,
          editIndex != null ? 'Partida actualizada.' : 'Partida agregada.',
          type: AppAlertType.success,
          duration: const Duration(seconds: 2),
        );
      }
    }
  }

  Future<void> _confirmRemovePartida(
    BuildContext context,
    ProjectFormProvider provider,
    int index,
  ) async {
    final nombre =
        provider.partidas[index]['descripcion']?.toString().trim() ?? '';
    final confirmed = await AppConfirmDialog.show(
      context,
      title: '¿Eliminar partida?',
      message:
          'Se eliminará "${nombre.isEmpty ? 'Partida #${index + 1}' : nombre}" junto con todas sus sub-partidas.',
      confirmText: 'Eliminar',
      cancelText: 'Cancelar',
      isDestructive: true,
    );
    if (confirmed) {
      provider.removePartida(index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ProjectFormProvider>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Encabezado y controles integrados en la parte superior
        Row(
          children: [
            const Icon(
              Icons.list_alt_rounded,
              size: 18,
              color: AppTheme.primaryColor,
            ),
            const SizedBox(width: 6),
            const Expanded(
              child: Text(
                'Partidas del Presupuesto',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.textPrimary,
                ),
              ),
            ),
            AppStatusBadge(
              label: '${provider.partidas.length} partidas',
              type: AppStatusType.info,
            ),
            if (provider.totalSubpartidas > 0) ...[
              const SizedBox(width: 6),
              AppStatusBadge(
                label: '${provider.totalSubpartidas} ítems',
                type: AppStatusType.neutral,
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            AppButton(
              text: 'Nueva Partida',
              icon: Icons.add_circle_outline_rounded,
              size: AppButtonSize.compact,
              variant: AppButtonVariant.secondary,
              borderRadius: 8,
              onPressed: () => _openPartidaDialog(context, provider),
            ),
            AppButton(
              text: 'Importar Excel',
              icon: Icons.table_view_rounded,
              size: AppButtonSize.compact,
              variant: AppButtonVariant.success,
              borderRadius: 8,
              onPressed: () =>
                  _showExcelImportInstructions(context, provider),
            ),
            if (provider.partidas.isNotEmpty)
              AppButton(
                text: 'Limpiar',
                icon: Icons.delete_sweep_rounded,
                size: AppButtonSize.compact,
                variant: AppButtonVariant.danger,
                borderRadius: 8,
                onPressed: () => _confirmClearAll(context, provider),
              ),
          ],
        ),
        const Divider(height: 20, color: Color(0xFFE2E8F0)),

        // Lista limpia de partidas o estado vacío
        if (provider.partidas.isEmpty)
          AppEmptyState(
            icon: Icons.playlist_add_rounded,
            title: 'Sin partidas registradas',
            description:
                'Crea tu primera partida con sus sub-partidas o importa un presupuesto desde Excel (.xlsx).',
            actionText: 'Nueva Partida',
            onAction: () => _openPartidaDialog(context, provider),
          )
        else ...[
          const Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: Text(
              'Toca una partida para ver sus sub-partidas o pulsa editar para modificarla.',
              style: TextStyle(
                fontSize: 11,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
          ...provider.partidas.asMap().entries.map(
                (e) => ProjectPartidaCard(
                  pIndex: e.key,
                  partida: e.value,
                  formatter: formatter,
                  onEdit: () =>
                      _openPartidaDialog(context, provider, editIndex: e.key),
                  onDelete: () =>
                      _confirmRemovePartida(context, provider, e.key),
                ),
              ),
        ],
      ],
    );
  }

  Future<void> _confirmClearAll(
    BuildContext context,
    ProjectFormProvider provider,
  ) async {
    final confirmed = await AppConfirmDialog.show(
      context,
      title: '¿Eliminar todas las partidas?',
      message:
          'Se eliminarán todas las partidas y sub-partidas cargadas. Esta acción no se puede deshacer.',
      confirmText: 'Sí, eliminar',
      cancelText: 'Cancelar',
      isDestructive: true,
    );

    if (confirmed && context.mounted) {
      provider.clearAllPartidas();
      AppAlert.showToast(
        context,
        'Todas las partidas han sido eliminadas.',
        type: AppAlertType.warning,
      );
    }
  }

  void _showExcelImportInstructions(
    BuildContext context,
    ProjectFormProvider provider,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 490),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.table_view_rounded,
                        color: AppTheme.successColor,
                        size: 20,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Formato de Excel Requerido',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Estructura obligatoria de 5 columnas (desde la fila 1):',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Vista previa visual de la hoja de Excel (.xlsx)
                  _buildExcelPreviewTable(),

                  const SizedBox(height: 12),
                  const AppAlert(
                    type: AppAlertType.info,
                    message:
                        'Filas con CANT. vacío o 0 se toman como Partidas. Filas con CANT. > 0 se agregan como Sub-partidas de la partida superior.',
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: AppButton(
                          text: 'Cancelar',
                          variant: AppButtonVariant.outlined,
                          size: AppButtonSize.compact,
                          isFullWidth: true,
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AppButton(
                          text: 'Subir Excel',
                          icon: Icons.upload_file_rounded,
                          variant: AppButtonVariant.success,
                          size: AppButtonSize.compact,
                          isFullWidth: true,
                          onPressed: () {
                            Navigator.pop(ctx);
                            _importExcel(context, provider);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExcelPreviewTable() {
    const borderColor = Color(0xFFCBD5E1);
    const headerBg = Color(0xFFF1F5F9);
    const excelGreen = Color(0xFF15803D);

    Widget cell({
      required String text,
      required double width,
      bool isHeader = false,
      bool isRowHeader = false,
      bool isPartida = false,
      TextAlign align = TextAlign.left,
      Color? textColor,
      Color? bgColor,
    }) {
      return Container(
        width: width,
        height: 25,
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
        decoration: BoxDecoration(
          color: bgColor ??
              (isHeader
                  ? headerBg
                  : (isPartida ? const Color(0xFFEFF6FF) : Colors.white)),
          border: Border.all(color: borderColor, width: 0.5),
        ),
        alignment: align == TextAlign.center
            ? Alignment.center
            : (align == TextAlign.right
                ? Alignment.centerRight
                : Alignment.centerLeft),
        child: Text(
          text,
          style: TextStyle(
            fontSize: isRowHeader ? 9.0 : (isHeader ? 10.0 : 9.5),
            fontWeight: isHeader || isPartida || isRowHeader
                ? FontWeight.bold
                : FontWeight.w500,
            color: textColor ??
                (isHeader
                    ? const Color(0xFF0F172A)
                    : (isRowHeader
                        ? const Color(0xFF64748B)
                        : (isPartida
                            ? const Color(0xFF1D4ED8)
                            : const Color(0xFF334155)))),
            fontFamily: isRowHeader || isHeader ? null : 'monospace',
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFCBD5E1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Barra de título simulando pestaña de Excel
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            color: const Color(0xFF0F172A),
            child: Row(
              children: [
                const Icon(
                  Icons.grid_on_rounded,
                  size: 14,
                  color: Color(0xFF22C55E),
                ),
                const SizedBox(width: 6),
                const Text(
                  'Hoja1.xlsx (Vista previa)',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF22C55E).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'Columnas A - E',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF4ADE80),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Tabla interactiva con scroll horizontal para móviles
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Fila de letras de columnas (Excel standard)
                Row(
                  children: [
                    cell(
                        text: '',
                        width: 26,
                        isRowHeader: true,
                        bgColor: const Color(0xFFE2E8F0)),
                    cell(
                        text: 'A',
                        width: 48,
                        isHeader: true,
                        align: TextAlign.center),
                    cell(
                        text: 'B',
                        width: 170,
                        isHeader: true,
                        align: TextAlign.center),
                    cell(
                        text: 'C',
                        width: 58,
                        isHeader: true,
                        align: TextAlign.center),
                    cell(
                        text: 'D',
                        width: 44,
                        isHeader: true,
                        align: TextAlign.center),
                    cell(
                        text: 'E',
                        width: 68,
                        isHeader: true,
                        align: TextAlign.center),
                  ],
                ),
                // Fila 1: Encabezados obligatorios
                Row(
                  children: [
                    cell(text: '1', width: 26, isRowHeader: true),
                    cell(
                        text: 'NO',
                        width: 48,
                        isHeader: true,
                        textColor: excelGreen),
                    cell(
                        text: 'PARTIDAS',
                        width: 170,
                        isHeader: true,
                        textColor: excelGreen),
                    cell(
                        text: 'CANT.',
                        width: 58,
                        isHeader: true,
                        align: TextAlign.right,
                        textColor: excelGreen),
                    cell(
                        text: 'UD',
                        width: 44,
                        isHeader: true,
                        align: TextAlign.center,
                        textColor: excelGreen),
                    cell(
                        text: 'PU',
                        width: 68,
                        isHeader: true,
                        align: TextAlign.right,
                        textColor: excelGreen),
                  ],
                ),
                // Fila 2: Ejemplo Partida 1 (CANT vacía o 0 = Partida)
                Row(
                  children: [
                    cell(text: '2', width: 26, isRowHeader: true),
                    cell(text: '1.00', width: 48, isPartida: true),
                    cell(
                        text: 'PRELIMINARES (Partida)',
                        width: 170,
                        isPartida: true),
                    cell(
                        text: '0',
                        width: 58,
                        isPartida: true,
                        align: TextAlign.right,
                        textColor: const Color(0xFF94A3B8)),
                    cell(text: '', width: 44, isPartida: true),
                    cell(text: '', width: 68, isPartida: true),
                  ],
                ),
                // Fila 3: Ejemplo Subpartida 1.01 (CANT > 0 = Subpartida)
                Row(
                  children: [
                    cell(text: '3', width: 26, isRowHeader: true),
                    cell(text: '1.01', width: 48),
                    cell(text: 'Limpieza y desbroce', width: 170),
                    cell(
                        text: '150.00',
                        width: 58,
                        align: TextAlign.right,
                        textColor: const Color(0xFF16A34A)),
                    cell(text: 'M2', width: 44, align: TextAlign.center),
                    cell(text: '45.00', width: 68, align: TextAlign.right),
                  ],
                ),
                // Fila 4: Ejemplo Subpartida 1.02
                Row(
                  children: [
                    cell(text: '4', width: 26, isRowHeader: true),
                    cell(text: '1.02', width: 48),
                    cell(text: 'Replanteo y nivelación', width: 170),
                    cell(
                        text: '85.00',
                        width: 58,
                        align: TextAlign.right,
                        textColor: const Color(0xFF16A34A)),
                    cell(text: 'M2', width: 44, align: TextAlign.center),
                    cell(text: '75.00', width: 68, align: TextAlign.right),
                  ],
                ),
                // Fila 5: Ejemplo Partida 2
                Row(
                  children: [
                    cell(text: '5', width: 26, isRowHeader: true),
                    cell(text: '2.00', width: 48, isPartida: true),
                    cell(
                        text: 'MOVIMIENTO TIERRA',
                        width: 170,
                        isPartida: true),
                    cell(
                        text: '',
                        width: 58,
                        isPartida: true,
                        align: TextAlign.right,
                        textColor: const Color(0xFF94A3B8)),
                    cell(text: '', width: 44, isPartida: true),
                    cell(text: '', width: 68, isPartida: true),
                  ],
                ),
                // Fila 6: Ejemplo Subpartida 2.01
                Row(
                  children: [
                    cell(text: '6', width: 26, isRowHeader: true),
                    cell(text: '2.01', width: 48),
                    cell(text: 'Excavación zapata muro', width: 170),
                    cell(
                        text: '24.00',
                        width: 58,
                        align: TextAlign.right,
                        textColor: const Color(0xFF16A34A)),
                    cell(text: 'M3', width: 44, align: TextAlign.center),
                    cell(text: '350.00', width: 68, align: TextAlign.right),
                  ],
                ),
              ],
            ),
          ),
          // Leyenda explicativa al pie de la tabla
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: const BoxDecoration(
              color: Color(0xFFF8FAFC),
              border: Border(
                top: BorderSide(color: Color(0xFFE2E8F0), width: 0.5),
              ),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline_rounded,
                    size: 13, color: Color(0xFF2563EB)),
                SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'Azul (CANT 0 o vacío) = Partida Principal · Blanco (CANT > 0) = Sub-partida',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF475569),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _importExcel(
    BuildContext context,
    ProjectFormProvider provider,
  ) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: const Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(
                strokeWidth: 2.5,
                color: AppTheme.accentColor,
              ),
              SizedBox(height: 14),
              Text(
                'Importando Partidas...',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              SizedBox(height: 4),
              Text(
                'Procesando archivo Excel, espera un momento',
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );

    try {
      final result = await ExcelParser.parseBudgetExcel();
      if (context.mounted) Navigator.of(context, rootNavigator: true).pop();

      if (result != null && result.isNotEmpty) {
        await provider.appendFromExcel(result);
        if (context.mounted) {
          AppAlert.showToast(
            context,
            'Se importaron ${result.length} partidas exitosamente.',
            type: AppAlertType.success,
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        AppAlert.showToast(
          context,
          'Error de importación: ${e.toString().replaceAll('Exception:', '').trim()}',
          type: AppAlertType.error,
          duration: const Duration(seconds: 4),
        );
      }
    }
  }
}
