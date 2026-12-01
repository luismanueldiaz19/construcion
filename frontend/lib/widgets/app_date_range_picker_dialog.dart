import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../core/app_theme.dart';
import 'app_button.dart';

/// Selector compacto de rango de fechas en diálogo flotante centrado.
///
/// A diferencia de `showDateRangePicker` nativo (que ocupa toda la pantalla
/// en móvil), este componente se abre como una tarjeta compacta con atajos
/// rápidos y calendario mensual interactivo.
class AppDateRangePickerDialog extends StatefulWidget {
  final DateTimeRange? initialDateRange;
  final DateTime firstDate;
  final DateTime lastDate;

  const AppDateRangePickerDialog({
    super.key,
    this.initialDateRange,
    required this.firstDate,
    required this.lastDate,
  });

  static Future<DateTimeRange?> show(
    BuildContext context, {
    DateTimeRange? initialDateRange,
    DateTime? firstDate,
    DateTime? lastDate,
  }) {
    return showDialog<DateTimeRange>(
      context: context,
      builder: (_) => AppDateRangePickerDialog(
        initialDateRange: initialDateRange,
        firstDate: firstDate ?? DateTime(2020),
        lastDate: lastDate ?? DateTime(2100),
      ),
    );
  }

  @override
  State<AppDateRangePickerDialog> createState() =>
      _AppDateRangePickerDialogState();
}

class _AppDateRangePickerDialogState extends State<AppDateRangePickerDialog> {
  static const _months = [
    'Enero',
    'Febrero',
    'Marzo',
    'Abril',
    'Mayo',
    'Junio',
    'Julio',
    'Agosto',
    'Septiembre',
    'Octubre',
    'Noviembre',
    'Diciembre',
  ];
  static const _weekDays = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];

  DateTime? _start;
  DateTime? _end;
  late DateTime _visibleMonth;

  @override
  void initState() {
    super.initState();
    if (widget.initialDateRange != null) {
      _start = _dateOnly(widget.initialDateRange!.start);
      _end = _dateOnly(widget.initialDateRange!.end);
      _visibleMonth = DateTime(_start!.year, _start!.month);
    } else {
      final now = DateTime.now();
      _visibleMonth = DateTime(now.year, now.month);
    }
  }

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  void _onDayTap(DateTime day) {
    final tapped = _dateOnly(day);
    setState(() {
      if (_start == null || (_start != null && _end != null)) {
        _start = tapped;
        _end = null;
      } else if (tapped.isBefore(_start!)) {
        _end = _start;
        _start = tapped;
      } else {
        _end = tapped;
      }
    });
  }

  void _applyPreset(DateTime start, DateTime end) {
    setState(() {
      _start = _dateOnly(start);
      _end = _dateOnly(end);
      _visibleMonth = DateTime(_end!.year, _end!.month);
    });
  }

  void _changeMonth(int delta) {
    final next = DateTime(_visibleMonth.year, _visibleMonth.month + delta);
    final minMonth = DateTime(widget.firstDate.year, widget.firstDate.month);
    final maxMonth = DateTime(widget.lastDate.year, widget.lastDate.month);
    if (!next.isBefore(minMonth) && !next.isAfter(maxMonth)) {
      setState(() => _visibleMonth = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd/MM/yyyy');
    final now = _dateOnly(DateTime.now());

    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 345),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Cabecera
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: AppTheme.accentColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.date_range_rounded,
                        size: 16,
                        color: AppTheme.accentColor,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Seleccionar Rango',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Resumen Desde -> Hasta
                Row(
                  children: [
                    Expanded(
                      child: _DateBoundPill(
                        label: 'DESDE',
                        value: _start != null ? fmt.format(_start!) : '--/--/----',
                        isActive: _start != null,
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        size: 14,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    Expanded(
                      child: _DateBoundPill(
                        label: 'HASTA',
                        value: _end != null
                            ? fmt.format(_end!)
                            : (_start != null ? fmt.format(_start!) : '--/--/----'),
                        isActive: _end != null || _start != null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Atajos rápidos
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _PresetChip(
                        label: 'Hoy',
                        onTap: () => _applyPreset(now, now),
                      ),
                      _PresetChip(
                        label: '7 días',
                        onTap: () => _applyPreset(
                          now.subtract(const Duration(days: 6)),
                          now,
                        ),
                      ),
                      _PresetChip(
                        label: '30 días',
                        onTap: () => _applyPreset(
                          now.subtract(const Duration(days: 29)),
                          now,
                        ),
                      ),
                      _PresetChip(
                        label: 'Este mes',
                        onTap: () => _applyPreset(
                          DateTime(now.year, now.month, 1),
                          DateTime(now.year, now.month + 1, 0),
                        ),
                      ),
                      _PresetChip(
                        label: 'Mes pasado',
                        onTap: () => _applyPreset(
                          DateTime(now.year, now.month - 1, 1),
                          DateTime(now.year, now.month, 0),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // Navegación del mes
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        onPressed: () => _changeMonth(-1),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 30,
                          minHeight: 30,
                        ),
                        icon: const Icon(
                          Icons.chevron_left_rounded,
                          size: 20,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      Text(
                        '${_months[_visibleMonth.month - 1]} ${_visibleMonth.year}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      IconButton(
                        onPressed: () => _changeMonth(1),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 30,
                          minHeight: 30,
                        ),
                        icon: const Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // Cabecera días de la semana
                Row(
                  children: _weekDays
                      .map(
                        (d) => Expanded(
                          child: Center(
                            child: Text(
                              d,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 4),

                // Cuadrícula de días del mes
                _buildMonthGrid(now),
                const SizedBox(height: 14),

                // Acciones (botones cómodos sin aplastar)
                Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        text: 'Cancelar',
                        variant: AppButtonVariant.outlined,
                        size: AppButtonSize.compact,
                        isFullWidth: true,
                        onPressed: () => Navigator.pop(context),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppButton(
                        text: 'Aplicar',
                        icon: Icons.check_rounded,
                        variant: AppButtonVariant.primary,
                        size: AppButtonSize.compact,
                        isFullWidth: true,
                        onPressed: _start == null
                            ? null
                            : () {
                                Navigator.pop(
                                  context,
                                  DateTimeRange(
                                    start: _start!,
                                    end: _end ?? _start!,
                                  ),
                                );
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
    );
  }

  Widget _buildMonthGrid(DateTime today) {
    final firstDayOfMonth = DateTime(_visibleMonth.year, _visibleMonth.month, 1);
    final daysInMonth =
        DateTime(_visibleMonth.year, _visibleMonth.month + 1, 0).day;
    // Monday = 1 -> leading empties = weekday - 1
    final leadingEmpty = firstDayOfMonth.weekday - 1;
    final totalCells = leadingEmpty + daysInMonth;
    final rowCount = (totalCells / 7).ceil();

    final effectiveEnd = _end ?? _start;

    return Column(
      children: List.generate(rowCount, (rowIdx) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 1.5),
          child: Row(
            children: List.generate(7, (colIdx) {
              final cellIndex = rowIdx * 7 + colIdx;
              final dayNum = cellIndex - leadingEmpty + 1;
              if (dayNum < 1 || dayNum > daysInMonth) {
                return const Expanded(child: SizedBox(height: 32));
              }

              final date =
                  DateTime(_visibleMonth.year, _visibleMonth.month, dayNum);
              final isDisabled = date.isBefore(_dateOnly(widget.firstDate)) ||
                  date.isAfter(_dateOnly(widget.lastDate));
              final isStart = _start != null && date == _start;
              final isEnd = effectiveEnd != null && date == effectiveEnd;
              final isInRange = _start != null &&
                  effectiveEnd != null &&
                  date.isAfter(_start!) &&
                  date.isBefore(effectiveEnd);
              final isToday = date == today;
              final isEndpoint = isStart || isEnd;

              return Expanded(
                child: GestureDetector(
                  onTap: isDisabled ? null : () => _onDayTap(date),
                  child: Container(
                    height: 32,
                    decoration: BoxDecoration(
                      color: isInRange
                          ? AppTheme.accentColor.withValues(alpha: 0.12)
                          : (isStart && _end != null && _end != _start)
                              ? AppTheme.accentColor.withValues(alpha: 0.12)
                              : (isEnd && _end != null && _end != _start)
                                  ? AppTheme.accentColor.withValues(alpha: 0.12)
                                  : Colors.transparent,
                      borderRadius: BorderRadius.horizontal(
                        left: isStart
                            ? const Radius.circular(16)
                            : Radius.zero,
                        right: isEnd
                            ? const Radius.circular(16)
                            : Radius.zero,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: isEndpoint
                            ? AppTheme.accentColor
                            : Colors.transparent,
                        shape: BoxShape.circle,
                        border: isToday && !isEndpoint
                            ? Border.all(
                                color: AppTheme.accentColor,
                                width: 1.2,
                              )
                            : null,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '$dayNum',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: isEndpoint || isToday
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: isDisabled
                              ? const Color(0xFFCBD5E1)
                              : (isEndpoint
                                  ? Colors.white
                                  : (isInRange
                                      ? AppTheme.accentColor
                                      : AppTheme.textPrimary)),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        );
      }),
    );
  }
}

class _DateBoundPill extends StatelessWidget {
  final String label;
  final String value;
  final bool isActive;

  const _DateBoundPill({
    required this.label,
    required this.value,
    required this.isActive,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: isActive
            ? AppTheme.accentColor.withValues(alpha: 0.06)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isActive
              ? AppTheme.accentColor.withValues(alpha: 0.3)
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
              color: Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 1),
          Text(
            value,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: isActive ? AppTheme.textPrimary : const Color(0xFF94A3B8),
            ),
          ),
        ],
      ),
    );
  }
}

class _PresetChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _PresetChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFF334155),
            ),
          ),
        ),
      ),
    );
  }
}
