import 'package:budget/colors.dart';
import 'package:budget/functions.dart';
import 'package:budget/widgets/button.dart';
import 'package:budget/widgets/openPopup.dart';
import 'package:budget/widgets/textInput.dart';
import 'package:budget/widgets/textWidgets.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

// A popup asking for one line of text (a UPI ID, a password). With confirm,
// a second field must match, for new passwords. validate returns the problem
// shown under the field, or null. Returns null when cancelled
Future<String?> openTextPrompt(
  BuildContext context, {
  required String title,
  String? description,
  required String label,
  String initialValue = "",
  bool obscure = false,
  bool confirm = false,
  String submitLabel = "Save",
  String? Function(String value)? validate,
  TextInputType? keyboardType,
  IconData? icon,
}) async {
  dynamic result = await openPopupCustom(
    context,
    title: title,
    child: _TextPrompt(
      description: description,
      label: label,
      initialValue: initialValue,
      obscure: obscure,
      confirm: confirm,
      submitLabel: submitLabel,
      validate: validate,
      keyboardType: keyboardType,
      icon: icon,
    ),
  );
  return result is String ? result : null;
}

class _TextPrompt extends StatefulWidget {
  const _TextPrompt({
    required this.description,
    required this.label,
    required this.initialValue,
    required this.obscure,
    required this.confirm,
    required this.submitLabel,
    required this.validate,
    required this.keyboardType,
    required this.icon,
  });
  final String? description;
  final String label;
  final String initialValue;
  final bool obscure;
  final bool confirm;
  final String submitLabel;
  final String? Function(String value)? validate;
  final TextInputType? keyboardType;
  final IconData? icon;

  @override
  State<_TextPrompt> createState() => _TextPromptState();
}

class _TextPromptState extends State<_TextPrompt> {
  late String value = widget.initialValue;
  String again = "";
  String? problem;

  void submit() {
    String? issue = widget.validate?.call(value);
    if (issue == null && widget.confirm && again != value)
      issue = "The two don't match";
    if (issue != null) {
      setState(() => problem = issue);
      return;
    }
    popRoute(context, value);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.description != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: 12),
            child: TextFont(
              text: widget.description!,
              fontSize: 14,
              maxLines: 10,
              textAlign: TextAlign.center,
              textColor: getColor(context, "textLight"),
            ),
          ),
        TextInput(
          labelText: widget.label,
          initialValue: widget.initialValue,
          obscureText: widget.obscure,
          autoFocus: true,
          autocorrect: false,
          keyboardType: widget.keyboardType,
          padding: EdgeInsetsDirectional.zero,
          icon: widget.icon,
          onChanged: (text) => setState(() {
            value = text;
            problem = null;
          }),
          onSubmitted: widget.confirm ? null : (_) => submit(),
        ),
        if (widget.confirm) ...[
          SizedBox(height: 10),
          TextInput(
            labelText: "Again",
            obscureText: widget.obscure,
            autocorrect: false,
            padding: EdgeInsetsDirectional.zero,
            icon: widget.icon,
            onChanged: (text) => setState(() {
              again = text;
              problem = null;
            }),
            onSubmitted: (_) => submit(),
          ),
        ],
        if (problem != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 8, start: 4),
            child: TextFont(
              text: problem!,
              fontSize: 13,
              maxLines: 3,
              textColor: getColor(context, "expenseAmount"),
            ),
          ),
        SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Button(
                label: "cancel".tr(),
                color: Theme.of(context).colorScheme.secondaryContainer,
                textColor: Theme.of(context).colorScheme.onSecondaryContainer,
                onTap: () => popRoute(context),
              ),
            ),
            SizedBox(width: 10),
            Expanded(
              child: Button(label: widget.submitLabel, onTap: submit),
            ),
          ],
        ),
      ],
    );
  }
}
