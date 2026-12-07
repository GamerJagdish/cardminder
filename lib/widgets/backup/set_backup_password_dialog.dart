import 'package:material_ui/material_ui.dart';
import '../../theme/app_theme.dart';
import '../../utils/password_strength.dart';
import '../common/responsive_dialog.dart';
import 'backup_password_field.dart';

/// Dialog to choose the password that encrypts a new backup. Pops with the
/// password, or null when cancelled.
class SetBackupPasswordDialog extends StatefulWidget {
  const SetBackupPasswordDialog({super.key});

  @override
  State<SetBackupPasswordDialog> createState() =>
      _SetBackupPasswordDialogState();
}

class _SetBackupPasswordDialogState extends State<SetBackupPasswordDialog> {
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState?.validate() ?? false) {
      Navigator.of(context).pop(_passwordController.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).colorScheme.primary;
    final mediaQuery = MediaQuery.of(context);
    final isLandscape = mediaQuery.orientation == Orientation.landscape;
    final verticalPadding = isLandscape || mediaQuery.size.height < 500
        ? 16.0
        : 24.0;

    return ResponsiveDialog(
      minWidth: 320,
      maxWidth: 440,
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: 24.0,
          vertical: verticalPadding,
        ),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: primaryColor.withValues(
                        alpha: isDark ? 0.16 : 0.10,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: primaryColor.withValues(
                          alpha: isDark ? 0.32 : 0.20,
                        ),
                        width: 1.0,
                      ),
                    ),
                    child: Center(
                      child: Icon(
                        Icons.lock_outline_rounded,
                        color: primaryColor,
                        size: 22,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Set Backup Password',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'At least ${PasswordStrength.minLength} characters',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark
                                ? AppTheme.textMuted
                                : AppTheme.slate600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                "Choose a password to encrypt your backup. You'll need it to "
                "restore your cards, and it can't be recovered if you forget it.",
                style: TextStyle(
                  fontSize: 13,
                  color: isDark
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF475569),
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              BackupPasswordField(
                controller: _passwordController,
                hintText: 'Password',
                autofocus: true,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
                validator: (value) {
                  if (PasswordStrength.characterCount(value ?? '') <
                      PasswordStrength.minLength) {
                    return 'Use at least ${PasswordStrength.minLength} characters';
                  }
                  return null;
                },
              ),
              if (_passwordController.text.isNotEmpty) ...[
                const SizedBox(height: 8),
                _StrengthHint(
                  strength: PasswordStrength.of(_passwordController.text),
                ),
              ],
              const SizedBox(height: 12),
              BackupPasswordField(
                controller: _confirmController,
                hintText: 'Confirm password',
                onSubmitted: (_) => _submit(),
                validator: (value) {
                  if (value != _passwordController.text) {
                    return "Passwords don't match";
                  }
                  return null;
                },
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 44,
                      child: TextButton(
                        onPressed: () => Navigator.of(context).pop(null),
                        style: TextButton.styleFrom(
                          backgroundColor: isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : Colors.black.withValues(alpha: 0.04),
                          foregroundColor: Theme.of(
                            context,
                          ).colorScheme.onSurface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(22),
                            side: BorderSide(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.10)
                                  : Colors.black.withValues(alpha: 0.08),
                              width: 1.0,
                            ),
                          ),
                        ),
                        child: const Text(
                          'Cancel',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 44,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: context.colors.buttonPrimaryBg,
                          foregroundColor: context.colors.buttonPrimaryFg,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(22),
                          ),
                        ),
                        onPressed: _submit,
                        child: const Text(
                          'Backup',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows how strong a password is and roughly how long it would take to
/// guess offline.
class _StrengthHint extends StatelessWidget {
  final PasswordStrength strength;

  const _StrengthHint({required this.strength});

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (strength.level) {
      PasswordStrengthLevel.weak => ('Weak', AppTheme.accentRose),
      PasswordStrengthLevel.fair => ('Fair', AppTheme.accentAmber),
      PasswordStrengthLevel.strong => ('Strong', AppTheme.accentEmerald),
    };

    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label: ',
            style: TextStyle(fontWeight: FontWeight.bold, color: color),
          ),
          TextSpan(
            text: '${strength.crackTimeText} for one gaming PC to guess',
          ),
        ],
      ),
      style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
    );
  }
}
