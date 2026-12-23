import 'package:dotted_border/dotted_border.dart';
import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:get/get.dart';
import 'package:getx_todo_list/app/core/material.dart';
import 'package:getx_todo_list/app/core/utils/extensions.dart';
import 'package:getx_todo_list/app/data/services/storage/models/task.dart';

import '../../../core/values/colors.dart';
import '../../../core/values/icons.dart';
import '../controller.dart';

class AddCard extends StatelessWidget {
  const AddCard({super.key});

  @override
  Widget build(BuildContext context) {
    var squareWidth = Get.width - 12.0.wp;
    return Container(
      width: squareWidth / 2,
      height: squareWidth / 2,
      margin: EdgeInsets.all(3.0.wp),
      child: InkWell(
        onTap: () => Get.defaultDialog(
          titlePadding: EdgeInsets.symmetric(vertical: 5.0.wp),
          radius: 5,
          title: 'Task Type',
          content: const _AddTaskForm(),
        ),
        child: DottedBorder(
          options: RectDottedBorderOptions(
            color: Colors.grey[400]!,
            dashPattern: const [8, 4],
          ),
          child: Center(
            child: Icon(Icons.add, size: 10.0.wp, color: Colors.grey),
          ),
        ),
      ),
    );
  }
}

class _AddTaskForm extends StatefulWidget {
  const _AddTaskForm();

  @override
  State<_AddTaskForm> createState() => _AddTaskFormState();
}

class _AddTaskFormState extends State<_AddTaskForm> {
  final _homeCtrl = Get.find<HomeController>();
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  TaskIcon _selected = taskIcons.first;

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final added = _homeCtrl.addTask(
      Task(
        title: _titleCtrl.text.trim(),
        icon: _selected.id,
        color: _selected.color.toHex(),
      ),
    );
    Get.back();
    if (added) {
      EasyLoading.showSuccess('Task added successfully');
    } else {
      EasyLoading.showError('Task already exists');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 3.0.wp),
            child: TextFormField(
              controller: _titleCtrl,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'Title',
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter your task title';
                }
                return null;
              },
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(vertical: 5.0.wp),
            child: Wrap(
              spacing: 2.0.wp,
              children: [
                for (final option in taskIcons)
                  ChoiceChip(
                    selectedColor: Colors.grey[200],
                    pressElevation: 0,
                    backgroundColor: Colors.white,
                    label: Icon(option.icon, color: option.color),
                    selected: _selected == option,
                    onSelected: (_) => setState(() => _selected = option),
                  ),
              ],
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: blue,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              minimumSize: const Size(150, 40),
            ),
            onPressed: _submit,
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
  }
}
