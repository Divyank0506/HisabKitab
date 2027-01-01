import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppFilterChipOption<T> {
  const AppFilterChipOption({
    required this.value,
    required this.label,
    this.icon,
  });

  final T value;
  final String label;
  final IconData? icon;
}

/// Reusable horizontal pill-chip selector matching the Dashboard quick-action
/// chips (`borderRadius: 20`). Automatically scrolls horizontally on narrow
/// screens so labels never wrap or clip.
class AppFilterChips<T> extends StatelessWidget {
  const AppFilterChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
  });

  final List<AppFilterChipOption<T>> options;
  final T selected;
  final ValueChanged<T> onSelected;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      child: Row(
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            _buildChip(context, scheme, options[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildChip(
    BuildContext context,
    ColorScheme scheme,
    AppFilterChipOption<T> option,
  ) {
    final isSelected = option.value == selected;
    return ChoiceChip(
      showCheckmark: false,
      avatar: option.icon == null
          ? null
          : Icon(
              option.icon,
              size: 16,
              color: isSelected
                  ? scheme.onPrimaryContainer
                  : scheme.primary,
            ),
      label: Text(
        option.label,
        maxLines: 1,
        softWrap: false,
        style: TextStyle(
          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      selected: isSelected,
      selectedColor: scheme.primaryContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      onSelected: (_) {
        HapticFeedback.selectionClick();
        onSelected(option.value);
      },
    );
  }
}
