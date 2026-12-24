import '../core/material.dart';

/// The layout for a sheet with a form: the fields scroll, and the button that
/// saves them always stays in view.
class FormSheet extends StatelessWidget {
  final List<Widget> fields;
  final Widget button;
  const FormSheet({super.key, required this.fields, required this.button});

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: fields,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: SizedBox(width: double.infinity, child: button),
        ),
      ],
    ),
  );
}
