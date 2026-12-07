import 'dart:io';
import 'package:material_ui/material_ui.dart';
import '../../services/backup_service.dart';
import '../../theme/app_theme.dart';
import '../common/responsive_dialog.dart';
import 'backup_password_field.dart';

/// Asks for the backup password, decrypts the file, and lets the user retry
/// right away if it's wrong. Pops with the restored [BackupData].
class UnlockBackupPasswordDialog extends StatefulWidget {
  final File file;

  const UnlockBackupPasswordDialog({super.key, required this.file});

  @override
  State<UnlockBackupPasswordDialog> createState() =>
      _UnlockBackupPasswordDialogState();
}

class _UnlockBackupPasswordDialogState
    extends State<UnlockBackupPasswordDialog> {
  final _passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isVerifying = false;
  String? _errorMessage;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _verifyAndUnlock() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final password = _passwordController.text;

    setState(() {
      _isVerifying = true;
      _errorMessage = null;
    });

    try {
      final backupData = await BackupService.decryptBackupFile(
        file: widget.file,
        password: password,
      );

      if (mounted) {
        Navigator.of(context).pop(backupData);
      }
    } on BackupException catch (e) {
      _showError(e.message, clearPassword: e.isWrongPassword);
    } catch (e) {
      _showError('Could not restore this backup: $e');
    }
  }

  void _showError(String message, {bool clearPassword = false}) {
    if (!mounted) return;
    setState(() {
      _isVerifying = false;
      _errorMessage = message;
      if (clearPassword) _passwordController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
                      color: AppTheme.accentEmerald.withValues(
                        alpha: isDark ? 0.16 : 0.10,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppTheme.accentEmerald.withValues(
                          alpha: isDark ? 0.32 : 0.20,
                        ),
                        width: 1.0,
                      ),
                    ),
                    child: const Center(
                      child: Icon(
                        Icons.key_rounded,
                        color: AppTheme.accentEmerald,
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
                          'Unlock Backup',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Enter the backup password',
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
                'Enter the password you chose when this backup was created. '
                'For backups made before passwords, enter your 4-digit PIN.',
                style: TextStyle(
                  fontSize: 13,
                  color: isDark
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF475569),
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),

              // Inline Error Message Card
              if (_errorMessage != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.accentRose.withValues(
                      alpha: isDark ? 0.16 : 0.10,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppTheme.accentRose.withValues(
                        alpha: isDark ? 0.35 : 0.25,
                      ),
                      width: 1.0,
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        color: AppTheme.accentRose,
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.accentRose,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],

              BackupPasswordField(
                controller: _passwordController,
                hintText: 'Password or old PIN',
                autofocus: true,
                onSubmitted: (_) => _verifyAndUnlock(),
                onChanged: (_) {
                  if (_errorMessage != null) {
                    setState(() => _errorMessage = null);
                  }
                },
                validator: (value) =>
                    (value ?? '').isEmpty ? 'Please enter the password' : null,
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
                        onPressed: _isVerifying ? null : _verifyAndUnlock,
                        child: _isVerifying
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: context.colors.buttonPrimaryFg,
                                ),
                              )
                            : const Text(
                                'Unlock',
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
