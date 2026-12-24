import "dart:async";

import "package:ente_base/models/accounts.dart";
import "package:ente_components/ente_components.dart";
import "package:ente_strings/ente_strings.dart";
import "package:flutter/material.dart";
import "package:flutter_test/flutter_test.dart";
import "package:photos/app_mode.dart";
import "package:photos/ente_theme_data.dart";
import "package:photos/service_locator.dart";
import "package:photos/ui/account/email_entry_page.dart";
import "package:photos/ui/account/login_page.dart";
import "package:photos/ui/account/ott_verification_page.dart";
import "package:photos/ui/account/password_entry_page.dart";
import "package:photos/ui/account/recovery_page.dart";
import "package:photos/ui/components/base_bottom_sheet.dart";

import "accounts_test_support.dart";

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final client = FakeAccountsClient();

  setUpAll(() => initializeAccountsTest(client));

  setUp(() {
    client.failure = null;
  });

  // The illustrations animate continuously, so pump a bounded stretch.
  Future<void> settle(WidgetTester tester, [int frames = 12]) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Widget app(Widget home) {
    return MaterialApp(
      theme: lightThemeData,
      localizationsDelegates: StringsLocalizations.localizationsDelegates,
      supportedLocales: StringsLocalizations.supportedLocales,
      home: home,
    );
  }

  testWidgets("login validates the email after typing pauses", (tester) async {
    await tester.pumpWidget(app(const LoginPage()));
    await settle(tester, 20);
    final context = tester.element(find.byType(LoginPage));
    expect(find.text("person@example.com"), findsOneWidget);
    expect(find.text(context.strings.validEmailAddress), findsNothing);
    expect(find.text(context.strings.invalidEmailAddress), findsNothing);

    await tester.enterText(find.byType(TextField), "bad@");
    await settle(tester, 20);
    expect(find.text(context.strings.invalidEmailAddress), findsOneWidget);
    expect(
      tester
          .widget<ButtonComponent>(find.byKey(const ValueKey("logInButton")))
          .isDisabled,
      isTrue,
    );

    await tester.enterText(find.byType(TextField), "new@example.com");
    await settle(tester, 20);
    expect(find.text(context.strings.validEmailAddress), findsOneWidget);
    expect(
      tester
          .widget<ButtonComponent>(find.byKey(const ValueKey("logInButton")))
          .isDisabled,
      isFalse,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets("header collapses while the keyboard is open", (tester) async {
    tester.view.physicalSize = const Size(375, 831);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 44);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(const LoginPage()));
    await settle(tester);
    final context = tester.element(find.byType(LoginPage));
    final title = find.text(context.strings.loginToEnte);
    expect(tester.getTopLeft(title).dy, greaterThan(200));

    tester.view.viewInsets = const FakeViewPadding(bottom: 291);
    await settle(tester);
    expect(tester.getTopLeft(title).dy, greaterThan(200));

    tester.view.viewInsets = FakeViewPadding.zero;
    await settle(tester);
    expect(tester.getTopLeft(title).dy, greaterThan(200));
    expect(tester.takeException(), isNull);
  });

  testWidgets("incorrect code clears the field and refocuses it", (
    tester,
  ) async {
    await tester.pumpWidget(
      app(const OTTVerificationPage("person@example.com")),
    );
    await settle(tester);
    client.failure = const AccountsError.incorrectEmailCode();
    final pin = tester.widget<PinInputComponent>(
      find.byType(PinInputComponent),
    );
    pin.controller.text = "123456";
    await settle(tester, 20);
    final context = tester.element(find.byType(OTTVerificationPage));
    expect(find.text(context.strings.incorrectCode), findsOneWidget);

    await tester.tap(find.byType(BottomSheetCloseButton));
    await settle(tester, 20);
    expect(find.text(context.strings.incorrectCode), findsNothing);
    expect(find.byType(OTTVerificationPage), findsOneWidget);
    expect(pin.controller.text, isEmpty);
    expect(pin.focusNode!.hasFocus, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets("forgot recovery key sheet closes from its button", (
    tester,
  ) async {
    await tester.pumpWidget(app(const RecoveryPage(isForgotPassword: true)));
    await settle(tester);
    final context = tester.element(find.byType(RecoveryPage));
    await tester.tap(find.text(context.strings.forgotRecoveryKey));
    await settle(tester);
    expect(
      find.text(context.strings.noRecoveryKeyNoDecryption),
      findsOneWidget,
    );

    await tester.tap(find.text(context.strings.ok));
    await settle(tester);
    expect(find.text(context.strings.noRecoveryKeyNoDecryption), findsNothing);
    expect(find.byType(RecoveryPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("sign-up asks only for an email before sending the code", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 831);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      app(const EmailEntryPage(showReferralSourceField: false)),
    );
    await settle(tester);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byType(CheckboxComponent), findsNothing);
    final button = find.byKey(const ValueKey("createAccountButton"));

    await tester.enterText(find.byType(TextField), "bad@");
    await settle(tester);
    expect(tester.widget<ButtonComponent>(button).isDisabled, isTrue);

    await tester.enterText(find.byType(TextField), "new@example.com");
    await settle(tester);
    expect(tester.widget<ButtonComponent>(button).isDisabled, isFalse);

    client.requests.clear();
    await tester.tap(button);
    await settle(tester, 20);
    expect(client.requests, [
      {"email": "new@example.com", "purpose": "signup", "mobile": false},
    ]);
    expect(find.byType(OTTVerificationPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("set password enables submission once passwords match", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 831);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      app(const PasswordEntryPage(mode: PasswordEntryMode.set)),
    );
    await settle(tester);
    final fields = find.byType(TextField);
    final button = find.byKey(const ValueKey("setPasswordButton"));
    await tester.enterText(fields.at(0), "correct horse battery staple");
    await tester.enterText(fields.at(1), "different");
    await settle(tester, 15);
    final context = tester.element(find.byType(PasswordEntryPage));
    expect(find.text(context.strings.passwordsDontMatch), findsOneWidget);
    expect(tester.widget<ButtonComponent>(button).isDisabled, isTrue);

    await tester.enterText(fields.at(1), "correct horse battery staple");
    await settle(tester, 15);
    expect(find.text(context.strings.passwordsMatch), findsOneWidget);
    expect(tester.widget<ButtonComponent>(button).isDisabled, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets("leaving an unfinished offline sign-up restores the gallery", (
    tester,
  ) async {
    await localSettings.setAppMode(AppMode.enteGallery);
    await tester.pumpWidget(app(const SizedBox()));
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      navigator.push(
        MaterialPageRoute(
          builder: (_) => const PasswordEntryPage(
            mode: PasswordEntryMode.set,
            returnToLocalGalleryOnExit: true,
          ),
        ),
      ),
    );
    await settle(tester);

    await tester.tap(find.byTooltip("Back"));
    await settle(tester);
    expect(find.byType(PasswordEntryPage), findsNothing);
    expect(localSettings.isLocalGalleryMode, isTrue);
    expect(tester.takeException(), isNull);
  });
}
