import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../provider/auth_provider.dart';
import '../services/api_service.dart';
import 'components.dart';

String? _newPasswordError(String? value) => (value ?? '').length < 8
    ? 'Use at least 8 characters'
    : null;

String? _requiredError(String? value) =>
    (value ?? '').trim().isEmpty ? 'This is required' : null;

Widget _field(
  String label,
  TextEditingController controller,
  String? Function(String?) validator, {
  bool obscure = true,
  TextInputType? keyboardType,
}) {
  return Padding(
    padding: const EdgeInsets.only(top: 12),
    child: TextFormField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
      validator: validator,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
    ),
  );
}

/// The frame shared by the account dialogs: a form, an error line and two buttons.
class _AccountDialog extends StatelessWidget {
  final String title;
  final String message;
  final List<Widget> fields;
  final GlobalKey<FormState> formKey;
  final String? error;
  final bool busy;
  final String actionLabel;
  final Color? actionColor;
  final VoidCallback onAction;

  const _AccountDialog({
    required this.title,
    required this.message,
    required this.fields,
    required this.formKey,
    required this.error,
    required this.busy,
    required this.actionLabel,
    required this.onAction,
    this.actionColor,
  });

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(message),
              ...fields,
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(error!, style: TextStyle(color: Colors.red[700])),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: actionColor),
          onPressed: busy ? null : onAction,
          child: Text(busy ? 'Please wait…' : actionLabel),
        ),
      ],
    );
  }
}

/// Asks for the email, then for the code sent to it and a new password.
class ForgotPasswordDialog extends StatefulWidget {
  final String email;
  const ForgotPasswordDialog({super.key, this.email = ''});

  @override
  State<ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<ForgotPasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final email = _email.text.trim().toLowerCase();
    try {
      if (!_codeSent) {
        await ApiService().requestPasswordReset(email);
        if (mounted) setState(() => _codeSent = true);
      } else {
        final message = await ApiService().confirmPasswordReset(
          username: email,
          code: _code.text.trim(),
          newPassword: _password.text,
        );
        if (!mounted) return;
        showErrorSnackBar(context, message, Icons.check_circle, Colors.green);
        Navigator.of(context).pop();
      }
    } on ApiHttpException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'Could not reach the server. Check your internet connection and try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AccountDialog(
      title: 'Password Recovery',
      message: _codeSent
          ? 'If ${_email.text.trim()} has an account, we sent it a code. It works for 15 minutes.'
          : 'Enter your email and we will send you a code to set a new password.',
      formKey: _formKey,
      error: _error,
      busy: _busy,
      actionLabel: _codeSent ? 'Set Password' : 'Send Code',
      onAction: _submit,
      fields: _codeSent
          ? [
              _field('Code', _code, _requiredError,
                  obscure: false, keyboardType: TextInputType.number),
              _field('New password', _password, _newPasswordError),
            ]
          : [
              _field('Email', _email, _requiredError,
                  obscure: false, keyboardType: TextInputType.emailAddress),
            ],
    );
  }
}

class ChangePasswordDialog extends ConsumerStatefulWidget {
  const ChangePasswordDialog({super.key});

  @override
  ConsumerState<ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends ConsumerState<ChangePasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref.read(authProvider.notifier).changePassword(
          currentPassword: _current.text,
          newPassword: _next.text,
        );
    if (!mounted) return;
    if (result['success'] == true) {
      showErrorSnackBar(context, 'Password changed.', Icons.check_circle, Colors.green);
      Navigator.of(context).pop();
    } else {
      setState(() {
        _busy = false;
        _error = result['error']?.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AccountDialog(
      title: 'Change Password',
      message: 'This signs you out on your other devices.',
      formKey: _formKey,
      error: _error,
      busy: _busy,
      actionLabel: 'Change',
      onAction: _submit,
      fields: [
        _field('Current password', _current, _requiredError),
        _field('New password', _next, _newPasswordError),
      ],
    );
  }
}

class DeleteAccountDialog extends ConsumerStatefulWidget {
  const DeleteAccountDialog({super.key});

  @override
  ConsumerState<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<DeleteAccountDialog> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result =
        await ref.read(authProvider.notifier).deleteAccount(_password.text);
    if (!mounted) return;
    if (result['success'] == true) {
      Navigator.of(context).pushNamedAndRemoveUntil('/Login', (_) => false);
    } else {
      setState(() {
        _busy = false;
        _error = result['error']?.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AccountDialog(
      title: 'Delete Account',
      message: 'This permanently deletes your account and all of your health records, '
          'on this phone and on the server. It cannot be undone.',
      formKey: _formKey,
      error: _error,
      busy: _busy,
      actionLabel: 'Delete Everything',
      actionColor: Colors.red[700],
      onAction: _submit,
      fields: [_field('Password', _password, _requiredError)],
    );
  }
}
