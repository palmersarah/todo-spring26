import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:todo/todo.dart';
import 'package:todo/services/notification_service.dart';
import 'package:intl/intl.dart';

class DetailsScreen extends StatefulWidget {
  final String todoId;
  final Todo initialTodo;

  const DetailsScreen({
    super.key,
    required this.todoId,
    required this.initialTodo,
  });

  @override
  State<DetailsScreen> createState() => _DetailsScreenState();
}

class _DetailsScreenState extends State<DetailsScreen> {
  late TextEditingController _textController;
  late DateTime? _dueAt;
  bool _isModified = false;
  bool _isLoading = false;
  final _notificationService = NotificationService();

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: widget.initialTodo.text);
    _dueAt = widget.initialTodo.dueAt;
    _textController.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _textController.removeListener(_onTextChanged);
    _textController.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    setState(() {
      _isModified = _textController.text != widget.initialTodo.text ||
          _dueAt != widget.initialTodo.dueAt;
    });
  }

  Future<void> _selectDate() async {
    final now = DateTime.now();
    final lastDate = DateTime(now.year + 1);
    
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: _dueAt ?? now,
      firstDate: now,
      lastDate: lastDate,
    );

    if (selectedDate != null) {
      if (mounted) {
        final selectedTime = await showTimePicker(
          context: context,
          initialTime: TimeOfDay.fromDateTime(_dueAt ?? now),
        );

        if (selectedTime != null) {
          setState(() {
            _dueAt = DateTime(
              selectedDate.year,
              selectedDate.month,
              selectedDate.day,
              selectedTime.hour,
              selectedTime.minute,
            );
            _isModified = true;
          });
        }
      }
    }
  }

  void _clearDueDate() {
    setState(() {
      _dueAt = null;
      _isModified = true;
    });
  }

  Future<void> _saveTodo() async {
    if (_textController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Todo text cannot be empty.')),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final updatedTodo = Todo(
        text: _textController.text.trim(),
        userId: widget.initialTodo.userId,
        createdAt: widget.initialTodo.createdAt,
        completedAt: widget.initialTodo.completedAt,
        dueAt: _dueAt,
      );

      await FirebaseFirestore.instance
          .collection('todos')
          .doc(widget.todoId)
          .update(updatedTodo.toSnapshot());

      // Handle notification scheduling
      final notificationId =
          NotificationService.generateNotificationId(widget.todoId);

      if (_dueAt != null) {
        // Schedule or reschedule notification
        await _notificationService.scheduleNotification(
          id: notificationId,
          title: 'Todo Reminder',
          body: _textController.text.trim(),
          scheduledTime: _dueAt!,
        );
      } else {
        // Clear notification if due date is removed
        await _notificationService.cancelNotification(notificationId);
      }

      setState(() {
        _isModified = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Todo saved successfully.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving todo: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _deleteTodo() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Todo'),
        content: const Text('Are you sure you want to delete this todo?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() {
      _isLoading = true;
    });

    try {
      // Cancel notification before deleting
      final notificationId =
          NotificationService.generateNotificationId(widget.todoId);
      await _notificationService.cancelNotification(notificationId);

      await FirebaseFirestore.instance
          .collection('todos')
          .doc(widget.todoId)
          .delete();

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Todo deleted successfully.')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error deleting todo: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Todo Details'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (_isModified) {
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Unsaved Changes'),
                  content:
                      const Text('You have unsaved changes. Do you want to discard them?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.pop(context);
                        Navigator.pop(context);
                      },
                      child: const Text('Discard'),
                    ),
                  ],
                ),
              );
            } else {
              Navigator.pop(context);
            }
          },
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Created At
                        Text(
                          'Created: ${widget.initialTodo.createdAt.toLocal()}',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: Colors.grey[600],
                              ),
                        ),
                        const SizedBox(height: 8),
                        if (widget.initialTodo.completedAt != null) ...[
                          Text(
                            'Completed: ${widget.initialTodo.completedAt!.toLocal()}',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: Colors.grey[600],
                                ),
                          ),
                          const SizedBox(height: 8),
                        ],

                        // Text Editor
                        TextField(
                          controller: _textController,
                          maxLines: null,
                          minLines: 5,
                          decoration: InputDecoration(
                            hintText: 'Enter todo text...',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            filled: true,
                            fillColor: Colors.grey[50],
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Due Date Section
                        Text(
                          'Due Date',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        if (_dueAt != null)
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.blue),
                              borderRadius: BorderRadius.circular(8),
                              color: Colors.blue[50],
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      DateFormat('MMM dd, yyyy')
                                          .format(_dueAt!.toLocal()),
                                      style: Theme.of(context).textTheme.bodyMedium,
                                    ),
                                    Text(
                                      DateFormat('hh:mm a')
                                          .format(_dueAt!.toLocal()),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(color: Colors.grey[600]),
                                    ),
                                  ],
                                ),
                                IconButton(
                                  icon: const Icon(Icons.close),
                                  onPressed: _clearDueDate,
                                ),
                              ],
                            ),
                          )
                        else
                          Text(
                            'No due date set',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: Colors.grey[600],
                                ),
                          ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            icon: Icon(_dueAt != null
                                ? Icons.edit_calendar
                                : Icons.add_alarm),
                            label: Text(_dueAt != null
                                ? 'Change Due Date'
                                : 'Set Due Date'),
                            onPressed: _selectDate,
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Action Buttons
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton(
                                onPressed: _isModified ? _saveTodo : null,
                                child: const Text('Save'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: FilledButton.tonal(
                                onPressed: _deleteTodo,
                                style: FilledButton.styleFrom(
                                  backgroundColor: Colors.red[50],
                                  foregroundColor: Colors.red,
                                ),
                                child: const Text('Delete'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        
                        // Test Notification Button
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            onPressed: () {
                              _notificationService.testNotification();
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Test notification sent. Check your device.')),
                              );
                            },
                            child: const Text('Test Notification'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
