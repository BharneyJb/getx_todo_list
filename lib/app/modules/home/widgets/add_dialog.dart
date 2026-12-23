import 'package:flutter_easyloading/flutter_easyloading.dart';
import 'package:get/get.dart';
import 'package:getx_todo_list/app/core/material.dart';
import 'package:getx_todo_list/app/core/utils/extensions.dart';

import '../../../core/values/icons.dart';
import '../../../data/services/storage/models/task.dart';
import '../controller.dart';

class AddDialog extends StatefulWidget {
  const AddDialog({super.key});

  @override
  State<AddDialog> createState() => _AddDialogState();
}

class _AddDialogState extends State<AddDialog> {
  final _homeCtrl = Get.find<HomeController>();
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  Task? _selected;

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final task = _selected;
    if (task == null) {
      EasyLoading.showError('Please select a task type');
      return;
    }
    if (_homeCtrl.addTodoTo(task, _titleCtrl.text.trim())) {
      EasyLoading.showSuccess('Todo item added');
      Get.back();
    } else {
      EasyLoading.showError('Todo item already exists');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            children: [
              Padding(
                padding: EdgeInsets.all(3.0.wp),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      onPressed: Get.back,
                      tooltip: 'Close',
                      icon: const Icon(Icons.close),
                    ),
                    TextButton(
                      style: const ButtonStyle(
                        overlayColor: WidgetStatePropertyAll(
                          Colors.transparent,
                        ),
                      ),
                      onPressed: _submit,
                      child: Text('Done', style: TextStyle(fontSize: 14.0.sp)),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 5.0.wp),
                child: Text(
                  'New Task',
                  style: TextStyle(
                    fontSize: 24.0.sp,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 5.0.wp),
                child: TextFormField(
                  controller: _titleCtrl,
                  decoration: InputDecoration(
                    focusedBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: Colors.grey[400]!),
                    ),
                  ),
                  autofocus: true,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter your todo item';
                    }
                    return null;
                  },
                ),
              ),
              Padding(
                padding: EdgeInsets.only(
                  top: 5.0.wp,
                  left: 5.0.wp,
                  right: 5.0.wp,
                  bottom: 2.0.wp,
                ),
                child: Text(
                  'Add to',
                  style: TextStyle(fontSize: 14.0.sp, color: Colors.grey),
                ),
              ),
              for (final task in _homeCtrl.tasks) _buildOption(task),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOption(Task task) {
    return InkWell(
      onTap: () => setState(() => _selected = task),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 3.0.wp, horizontal: 5.0.wp),
        child: Row(
          children: [
            Icon(iconFor(task.icon), color: HexColor.fromHex(task.color)),
            SizedBox(width: 3.0.wp),
            Expanded(
              child: Text(
                task.title,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.0.sp,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (_selected == task) const Icon(Icons.check, color: Colors.blue),
          ],
        ),
      ),
    );
  }
}
