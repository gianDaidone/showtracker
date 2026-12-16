import 'package:flutter/material.dart';

/// Campo di ricerca comune: capsula del tema, lente arancione e cancella.
class AppSearchField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback onClear;
  final String hint;
  final bool autofocus;

  const AppSearchField({
    super.key,
    required this.controller,
    required this.onClear,
    required this.hint,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = true,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      autofocus: autofocus,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.search_rounded),
        hintText: hint,
        suffixIcon: ValueListenableBuilder(
          valueListenable: controller,
          builder: (_, value, __) => value.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: 'Cancella',
                  icon: const Icon(Icons.cancel_outlined),
                  onPressed: onClear,
                ),
        ),
      ),
    );
  }
}
