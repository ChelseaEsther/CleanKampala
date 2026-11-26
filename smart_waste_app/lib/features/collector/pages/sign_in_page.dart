import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/app_colors.dart';
import '../../../shared/widgets/recycle_badge.dart';
import '../providers/collector_providers.dart';
import '../services/collector_api_client.dart';
import '../services/collector_api_config.dart';
import '../services/collector_token_store.dart';

class SignInPage extends ConsumerStatefulWidget {
  const SignInPage({super.key});

  @override
  ConsumerState<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends ConsumerState<SignInPage> {
  final _formKey = GlobalKey<FormState>();
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _passwordVisible = false;
  bool _isSigningIn = false;
  String? _signInError;

  @override
  void dispose() {
    _identifierController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSigningIn = true;
      _signInError = null;
    });
    try {
      await ref
          .read(taskRepositoryProvider)
          .signIn(_identifierController.text, _passwordController.text);
      ref.invalidate(currentCollectorProvider);
      ref.invalidate(myAssignedTasksProvider);
    } on CollectorAuthenticationException {
      if (mounted) {
        setState(() {
          _signInError = 'Email or password is incorrect. Check your details and try again.';
        });
      }
    } on CollectorApiException catch (error) {
      if (mounted) setState(() => _signInError = error.message);
    } on CollectorTokenStorageException catch (error) {
      if (mounted) setState(() => _signInError = error.message);
    } on CollectorApiConfigurationException catch (error) {
      if (mounted) setState(() => _signInError = error.message);
    } catch (_) {
      if (mounted) {
        setState(() {
          _signInError = 'We couldn’t sign you in. Please try again.';
        });
      }
    } finally {
      if (mounted) setState(() => _isSigningIn = false);
    }
  }

  void _showPasswordHelp() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.support_agent_rounded, color: AppColors.forest),
        title: const Text('Need a password reset?'),
        content: const Text(
          'Please contact your supervisor to reset your password.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Scaffold(
      backgroundColor: AppColors.ivory,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.only(bottom: bottomInset > 0 ? 20 : 12),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Column(
                children: [
                  _SignInHeader(height: constraints.maxHeight * .39),
                  Transform.translate(
                    offset: const Offset(0, -42),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: _buildFormCard(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFormCard(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: AppColors.forest.withValues(alpha: .10),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Team member sign-in',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Use your authorised team account to continue.',
              style: TextStyle(color: AppColors.textMuted, height: 1.45),
            ),
            const SizedBox(height: 22),
            TextFormField(
              controller: _identifierController,
              enabled: !_isSigningIn,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [
                AutofillHints.username,
                AutofillHints.email,
              ],
              decoration: _inputDecoration(
                label: 'Email address',
                hint: 'Enter your authorised team email',
                icon: Icons.person_outline_rounded,
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Enter your email address.'
                  : null,
              onChanged: (_) => _clearError(),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _passwordController,
              enabled: !_isSigningIn,
              obscureText: !_passwordVisible,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) => _isSigningIn ? null : _signIn(),
              decoration:
                  _inputDecoration(
                    label: 'Password',
                    hint: 'Enter your password',
                    icon: Icons.lock_outline_rounded,
                  ).copyWith(
                    suffixIcon: IconButton(
                      tooltip: _passwordVisible
                          ? 'Hide password'
                          : 'Show password',
                      onPressed: _isSigningIn
                          ? null
                          : () => setState(
                              () => _passwordVisible = !_passwordVisible,
                            ),
                      icon: Icon(
                        _passwordVisible
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                    ),
                  ),
              validator: (value) => value == null || value.isEmpty
                  ? 'Enter your password.'
                  : null,
              onChanged: (_) => _clearError(),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _isSigningIn ? null : _showPasswordHelp,
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                child: const Text('Forgot password?'),
              ),
            ),
            if (_signInError != null) ...[
              _SignInError(message: _signInError!),
              const SizedBox(height: 14),
            ],
            SizedBox(
              height: 56,
              child: ElevatedButton(
                onPressed: _isSigningIn ? null : _signIn,
                child: _isSigningIn
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      )
                    : const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.login_rounded),
                          SizedBox(width: 10),
                          Text('Sign in'),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 18),
            const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.verified_user_outlined,
                  size: 18,
                  color: AppColors.forest,
                ),
                SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'For authorised collection team members only.',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    required String hint,
    required IconData icon,
  }) => InputDecoration(
    labelText: label,
    hintText: hint,
    prefixIcon: Icon(icon, color: AppColors.textMuted),
    filled: true,
    fillColor: const Color(0xFFFAFBFA),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(15),
      borderSide: const BorderSide(color: Color(0xFFDCE3DE)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(15),
      borderSide: const BorderSide(color: Color(0xFFDCE3DE)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(15),
      borderSide: const BorderSide(color: AppColors.forest, width: 1.6),
    ),
    errorMaxLines: 2,
  );

  void _clearError() {
    if (_signInError != null) setState(() => _signInError = null);
  }
}

class _SignInHeader extends StatelessWidget {
  const _SignInHeader({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height.clamp(230, 320),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Container(color: AppColors.forest),
            Positioned(
              top: -64,
              right: -34,
              child: _DecorationCircle(size: 210),
            ),
            Positioned(
              left: -70,
              bottom: -120,
              child: _DecorationCircle(size: 210),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 18, 24, 62),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const RecycleBadge(size: 68, shadow: true),
                  const SizedBox(height: 14),
                  Text(
                    'CleanKampala Team',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(
                      color: Colors.white,
                      fontSize: 25,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 7),
                  const Text(
                    'Sign in to view your team’s collection tasks.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFFE3EFE6),
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DecorationCircle extends StatelessWidget {
  const _DecorationCircle({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white.withValues(alpha: .07), width: 28),
    ),
  );
}

class _SignInError extends StatelessWidget {
  const _SignInError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFFFF0EF),
      borderRadius: BorderRadius.circular(13),
      border: Border.all(color: const Color(0xFFF1C7C4)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.error_outline_rounded,
          size: 20,
          color: Color(0xFFB3261E),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            message,
            style: const TextStyle(
              color: Color(0xFF8F1D18),
              fontSize: 13,
              height: 1.4,
            ),
          ),
        ),
      ],
    ),
  );
}
