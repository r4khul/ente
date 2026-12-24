import 'dart:async';

import 'package:email_validator/email_validator.dart';
import "package:ente_components/ente_components.dart";
import "package:ente_strings/ente_strings.dart";
import 'package:flutter/material.dart';
import 'package:photos/core/configuration.dart';
import "package:photos/service_locator.dart";
import 'package:photos/services/account/user_service.dart';
import "package:photos/ui/account/login_page.dart";
import "package:photos/ui/account/onboarding_page_scaffold.dart";
import 'package:photos/ui/common/web_page.dart';
import "package:styled_text/styled_text.dart";

class EmailEntryPage extends StatefulWidget {
  const EmailEntryPage({
    super.key,
    this.showReferralSourceField = true,
    this.referralSource,
  });

  final bool showReferralSourceField;
  final String? referralSource;

  @override
  State<EmailEntryPage> createState() => _EmailEntryPageState();
}

class _EmailEntryPageState extends State<EmailEntryPage> {
  final _config = Configuration.instance;
  final _emailController = TextEditingController();

  String? _email;
  String _referralSource = '';
  bool _emailIsValid = false;
  bool _showEmailValidation = false;
  bool _hasInstallSource = false;
  Timer? _emailValidationTimer;

  @override
  void initState() {
    super.initState();
    _referralSource = widget.referralSource?.trim() ?? '';
    if (widget.showReferralSourceField) {
      unawaited(_updateReferralSourceFieldVisibility());
    }
    final storedEmail = _config.getEmail();
    if (storedEmail != null && storedEmail.isNotEmpty) {
      _email = storedEmail;
      _emailController.text = storedEmail;
      _emailIsValid = EmailValidator.validate(storedEmail);
    }
  }

  @override
  void dispose() {
    _emailValidationTimer?.cancel();
    _emailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return OnboardingPageScaffold(
      title: context.strings.createAccountTitle,
      illustration: OnboardingIllustration.login,
      showDeveloperSettingsTapArea: true,
      body: _getBody(),
      actions: [
        TextFieldTapRegion(
          groupId: _emailController,
          child: ButtonComponent(
            key: const ValueKey("createAccountButton"),
            label: context.strings.continueLabel,
            shouldShowSuccessState: false,
            isDisabled: !_emailIsValid,
            onTap: _emailIsValid ? _submitCreateAccount : null,
          ),
        ),
        OnboardingAccountPrompt(
          question: context.strings.alreadyHaveAnAccount,
          actionLabel: context.strings.logInLabel,
          onTap: () async {
            FocusScope.of(context).unfocus();
            await Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const LoginPage()));
          },
        ),
      ],
    );
  }

  Widget _getBody() {
    return AutofillGroup(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextInputComponent(
            key: const ValueKey("emailInputField"),
            label: context.strings.email,
            hintText: context.strings.emailHint,
            controller: _emailController,
            groupId: _emailController,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            autocorrect: false,
            isRequired: true,
            textInputAction: _showReferralSourceField
                ? TextInputAction.next
                : TextInputAction.done,
            onSubmit: _showReferralSourceField
                ? null
                : (_) => _submitCreateAccount(),
            onChanged: _onEmailChanged,
            message: _showEmailValidation
                ? _emailIsValid
                      ? context.strings.validEmailAddress
                      : context.strings.invalidEmailAddress
                : null,
            messageType: !_showEmailValidation
                ? TextInputComponentMessageType.helper
                : _emailIsValid
                ? TextInputComponentMessageType.success
                : TextInputComponentMessageType.alert,
          ),
          if (_showReferralSourceField) ...[
            const SizedBox(height: Spacing.xl),
            TextInputComponent(
              label: context.strings.hearUsWhereTitle,
              groupId: _emailController,
              autocorrect: false,
              shouldUnfocusOnClearOrSubmit: true,
              onSubmit: (_) => _submitCreateAccount(),
              onChanged: (value) {
                _referralSource = value.trim();
              },
            ),
          ],
          const SizedBox(height: Spacing.xl),
          _getTermsNotice(),
        ],
      ),
    );
  }

  bool get _showReferralSourceField =>
      widget.showReferralSourceField && !_hasInstallSource;

  String get _routeSource => widget.referralSource?.trim() ?? '';

  Future<void> _submitCreateAccount() async {
    if (!_emailIsValid) {
      return;
    }
    await UserService.instance.setEmail(_email!);
    await UserService.instance.setRefSource(
      await _referralSourceForSubmission(),
    );
    if (!mounted) return;
    await UserService.instance.sendOtt(
      context,
      _email!,
      isCreateAccountScreen: true,
      purpose: "signup",
    );
  }

  Future<void> _updateReferralSourceFieldVisibility() async {
    final hasInstallSource = await installSourceService.hasInstallSource();
    _setHasInstallSource(hasInstallSource);
  }

  Future<String> _referralSourceForSubmission() async {
    if (!widget.showReferralSourceField) {
      return _routeSource;
    }
    if (_hasInstallSource) {
      return _routeSource;
    }
    final hasInstallSource = await installSourceService.hasInstallSource();
    _setHasInstallSource(hasInstallSource);
    return hasInstallSource ? _routeSource : _referralSource;
  }

  void _setHasInstallSource(bool hasInstallSource) {
    if (mounted && hasInstallSource != _hasInstallSource) {
      setState(() {
        _hasInstallSource = hasInstallSource;
      });
    }
  }

  void _onEmailChanged(String value) {
    final trimmed = value.trim();
    if (trimmed == _email) return;
    _emailValidationTimer?.cancel();

    final isValid = EmailValidator.validate(trimmed);

    setState(() {
      _email = trimmed;
      _emailIsValid = isValid;
      _showEmailValidation = false;
    });

    if (trimmed.isNotEmpty) {
      _emailValidationTimer = Timer(const Duration(milliseconds: 1500), () {
        if (mounted) {
          setState(() {
            _showEmailValidation = true;
          });
        }
      });
    }
  }

  Widget _getTermsNotice() {
    final textStyle = TextStyles.body.copyWith(
      color: context.componentColors.textLighter,
    );
    final linkStyle = textStyle.copyWith(
      decoration: TextDecoration.underline,
      decorationColor: textStyle.color,
    );
    return StyledText(
      text: context.strings.byAgreeing,
      style: textStyle,
      tags: {
        'terms': StyledTextActionTag(
          (String? text, Map<String?, String?> attrs) =>
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (BuildContext context) {
                    return WebPage(
                      context.strings.termsOfServicesTitle,
                      "https://ente.com/terms",
                    );
                  },
                ),
              ),
          style: linkStyle,
        ),
        'policy': StyledTextActionTag(
          (String? text, Map<String?, String?> attrs) =>
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (BuildContext context) {
                    return WebPage(
                      context.strings.privacyPolicyTitle,
                      "https://ente.com/privacy",
                    );
                  },
                ),
              ),
          style: linkStyle,
        ),
      },
    );
  }
}
