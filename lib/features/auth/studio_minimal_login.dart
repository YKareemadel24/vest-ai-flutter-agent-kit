import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Presentation-only sign-in screen. The host app owns auth and navigation.
/// Pass a user-facing [errorText], never an exception or provider response.
class StudioMinimalLogin extends StatefulWidget {
  const StudioMinimalLogin({
    super.key,
    required this.onSignIn,
    required this.onGoogle,
    this.onGuest,
    this.onForgotPassword,
    this.onCreateAccount,
    this.emailValidator,
    this.passwordValidator,
    this.isSubmitting = false,
    this.errorText,
  });

  final Future<void> Function(String email, String password) onSignIn;
  final VoidCallback onGoogle;
  final VoidCallback? onGuest;
  final ValueChanged<String>? onForgotPassword;
  final VoidCallback? onCreateAccount;
  final FormFieldValidator<String>? emailValidator;
  final FormFieldValidator<String>? passwordValidator;
  final bool isSubmitting;
  final String? errorText;

  @override
  State<StudioMinimalLogin> createState() => _StudioMinimalLoginState();
}

const _canvas = Color(0xFFFFFBF6);
const _ink = Color(0xFF312016);
const _muted = Color(0xFF68574A);
const _accent = Color(0xFFA6431A);
const _outline = Color(0xFFB59C8F);
const _rule = Color(0xFFEDE0D3);
const _error = Color(0xFF9E2525);

class _StudioMinimalLoginState extends State<StudioMinimalLogin> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _hidden = true;
  bool _pending = false;
  bool get _busy => _pending || widget.isSubmitting;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() => _pending = true);
    try {
      await widget.onSignIn(_email.text.trim(), _password.text);
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  InputDecoration _decoration(String label, String hint, {Widget? suffix}) {
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: BorderSide(color: color, width: width),
        );

    return InputDecoration(
      labelText: label,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      labelStyle: const TextStyle(color: _ink, fontWeight: FontWeight.w600),
      hintText: hint,
      hintStyle: const TextStyle(color: _muted),
      errorStyle: const TextStyle(color: _error),
      fillColor: Colors.white,
      filled: true,
      contentPadding: const EdgeInsetsDirectional.fromSTEB(15, 15, 12, 15),
      suffixIcon: suffix,
      border: border(_outline),
      enabledBorder: border(_outline),
      focusedBorder: border(_accent, 2),
      errorBorder: border(_error),
      focusedErrorBorder: border(_error, 2),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme
        .apply(bodyColor: _ink, displayColor: _ink);
    final link = TextButton.styleFrom(
      foregroundColor: _ink,
      minimumSize: const Size(48, 48),
      textStyle: const TextStyle(fontWeight: FontWeight.w700),
    );
    final failure = widget.errorText;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: _canvas,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Align(
                alignment: Alignment.topCenter,
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsetsDirectional.fromSTEB(26, 27, 26, 24),
                  child: AutofillGroup(
                    onDisposeAction: AutofillContextAction.cancel,
                    child: Form(
                      key: _form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _BrandRow(),
                          const SizedBox(height: 39),
                          Semantics(
                            header: true,
                            child: Text(
                              'Welcome back.',
                              style: textTheme.displaySmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.8,
                              ),
                            ),
                          ),
                          const SizedBox(height: 9),
                          Text(
                            'Your wardrobe, styled for today.',
                            style: textTheme.bodyLarge?.copyWith(color: _muted),
                          ),
                          const SizedBox(height: 27),
                          const _OutfitPreview(),
                          const SizedBox(height: 24),
                          const Divider(color: _rule, height: 1),
                          const SizedBox(height: 22),
                          Semantics(
                            header: true,
                            child: Text(
                              'Sign in to Vest AI',
                              style: textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(height: 27),
                          TextFormField(
                            key: const Key('studio-email'),
                            controller: _email,
                            readOnly: _busy,
                            style: const TextStyle(color: _ink),
                            cursorColor: _accent,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.username],
                            autocorrect: false,
                            decoration: _decoration('Email', 'you@example.com'),
                            validator:
                                widget.emailValidator ??
                                (value) => (value?.trim().isEmpty ?? true)
                                    ? 'Enter your email.'
                                    : null,
                          ),
                          const SizedBox(height: 20),
                          TextFormField(
                            key: const Key('studio-password'),
                            controller: _password,
                            readOnly: _busy,
                            style: const TextStyle(color: _ink),
                            cursorColor: _accent,
                            obscureText: _hidden,
                            textInputAction: TextInputAction.done,
                            autofillHints: const [AutofillHints.password],
                            autocorrect: false,
                            enableSuggestions: false,
                            decoration: _decoration(
                              'Password',
                              'Enter your password',
                              suffix: IconButton(
                                tooltip: _hidden
                                    ? 'Show password'
                                    : 'Hide password',
                                color: _muted,
                                onPressed: () =>
                                    setState(() => _hidden = !_hidden),
                                icon: Icon(
                                  _hidden
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                            validator:
                                widget.passwordValidator ??
                                (value) => (value?.isEmpty ?? true)
                                    ? 'Enter your password.'
                                    : null,
                            onFieldSubmitted: (_) => _submit(),
                          ),
                          if (widget.onForgotPassword != null)
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: TextButton(
                                style: link,
                                onPressed: _busy
                                    ? null
                                    : () => widget.onForgotPassword!(
                                        _email.text.trim(),
                                      ),
                                child: const Text('Forgot password?'),
                              ),
                            )
                          else
                            const SizedBox(height: 16),
                          if (failure != null && failure.isNotEmpty) ...[
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                failure,
                                style: textTheme.bodyMedium?.copyWith(
                                  color: _error,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          FilledButton(
                            key: const Key('studio-sign-in'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(48, 54),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              backgroundColor: _accent,
                              foregroundColor: Colors.white,
                              disabledBackgroundColor: const Color(0xFFF1E0D5),
                              disabledForegroundColor: _ink,
                            ),
                            onPressed: _busy ? null : _submit,
                            child: Row(
                              children: [
                                const SizedBox(width: 22),
                                Expanded(
                                  child: Text(
                                    _busy ? 'Signing in…' : 'Sign in',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (_busy)
                                  const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: _accent,
                                    ),
                                  )
                                else
                                  const Icon(Icons.arrow_forward, size: 21),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _ink,
                              minimumSize: const Size(48, 50),
                            ),
                            onPressed: _busy ? null : widget.onGoogle,
                            child: const Text('Continue with Google'),
                          ),
                          if (widget.onGuest != null)
                            TextButton(
                              style: link,
                              onPressed: _busy ? null : widget.onGuest,
                              child: const Text('Continue as guest'),
                            ),
                          if (widget.onCreateAccount != null) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              alignment: WrapAlignment.center,
                              children: [
                                const Text(
                                  'New to Vest AI?',
                                  style: TextStyle(color: _muted),
                                ),
                                TextButton(
                                  style: link,
                                  onPressed: _busy
                                      ? null
                                      : widget.onCreateAccount,
                                  child: const Text('Create account'),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BrandRow extends StatelessWidget {
  const _BrandRow();

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 12,
    runSpacing: 8,
    children: [
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xFFF9E9DA),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Image.asset(
                'assets/vest_mark.png',
                width: 25,
                height: 25,
                excludeFromSemantics: true,
              ),
            ),
          ),
          const SizedBox(width: 10),
          const Text(
            'Vest AI',
            style: TextStyle(
              color: _ink,
              fontSize: 21,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF3E8),
          border: Border.all(color: const Color(0xFFF1DDCB)),
          borderRadius: BorderRadius.circular(100),
        ),
        child: const Text(
          '✦  AI STYLIST',
          style: TextStyle(
            color: _accent,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ],
  );
}

class _OutfitPreview extends StatelessWidget {
  const _OutfitPreview();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(17),
    decoration: BoxDecoration(
      color: const Color(0xFFF8E9DB),
      border: Border.all(color: const Color(0xFFF1D9C6)),
      borderRadius: BorderRadius.circular(19),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final typeScale = MediaQuery.textScalerOf(context).scale(14) / 14;
        return Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'OUTFIT PREVIEW',
                    style: TextStyle(
                      color: _accent,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.1,
                    ),
                  ),
                  SizedBox(height: 10),
                  Text(
                    'Light layers',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 10),
                  _SampleTemperature(),
                ],
              ),
            ),
            if (constraints.maxWidth >= 210 && typeScale <= 1.35) ...[
              const SizedBox(width: 8),
              const ExcludeSemantics(
                child: CustomPaint(size: Size(104, 96), painter: _Swatches()),
              ),
            ],
          ],
        );
      },
    ),
  );
}

// A static outfit example, not a live weather reading.
class _SampleTemperature extends StatelessWidget {
  const _SampleTemperature();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Example weather: 23 degrees Celsius',
    excludeSemantics: true,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF9F2),
        borderRadius: BorderRadius.circular(100),
      ),
      child: const Wrap(
        spacing: 5,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Icon(Icons.wb_sunny_outlined, size: 15, color: _accent),
          Text('Sample 23°C', style: TextStyle(color: _ink, fontSize: 13)),
        ],
      ),
    ),
  );
}

class _Swatches extends CustomPainter {
  const _Swatches();

  @override
  void paint(Canvas canvas, Size size) {
    void swatch(double x, double angle, Color base, Color seam) {
      canvas.save();
      canvas.translate(x, 47);
      canvas.rotate(angle);
      final paint = Paint()..color = base;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-24, -33, 48, 66),
          const Radius.circular(7),
        ),
        paint,
      );
      paint
        ..color = seam
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-20, -29, 40, 49),
          const Radius.circular(4),
        ),
        paint,
      );
      for (var y = -23.0; y < 16; y += 4) {
        canvas.drawLine(Offset(-17, y), Offset(17, y), paint);
      }
      paint.style = PaintingStyle.fill;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-16, 24, 13, 3),
          const Radius.circular(1.5),
        ),
        paint,
      );
      canvas.restore();
    }

    swatch(28, -0.31, const Color(0xFFCB946A), const Color(0xFFDFB491));
    swatch(52, -0.07, const Color(0xFFF5D8B3), const Color(0xFFE2BA92));
    swatch(76, 0.26, const Color(0xFF6D4637), const Color(0xFF956C58));
  }

  @override
  bool shouldRepaint(covariant _Swatches oldDelegate) => false;
}
