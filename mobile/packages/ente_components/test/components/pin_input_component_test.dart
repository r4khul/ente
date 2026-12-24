import "package:ente_components/ente_components.dart";
import "package:flutter/gestures.dart";
import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";

void main() {
  testWidgets(
    "PinInputComponent hides selection handles and keeps paste",
    variant: TargetPlatformVariant.only(TargetPlatform.android),
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => switch (call.method) {
          "Clipboard.hasStrings" => {"value": true},
          "Clipboard.getData" => {"text": "Your code is 654 321"},
          _ => null,
        },
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final controller = TextEditingController(text: "12");
      addTearDown(controller.dispose);
      String? completedValue;

      await tester.pumpWidget(
        _wrap(
          PinInputComponent(
            controller: controller,
            onCompleted: (value) => completedValue = value,
          ),
        ),
      );
      final pinInput = find.byType(PinInputComponent);
      final editableText = tester.state<EditableTextState>(
        find.byType(EditableText),
      );

      await tester.tap(pinInput);
      await tester.pump(kDoubleTapTimeout);
      await tester.tap(pinInput);
      await tester.pumpAndSettle();

      expect(controller.selection, const TextSelection.collapsed(offset: 2));
      expect(editableText.selectionOverlay?.handlesAreVisible, isNot(true));

      await tester.longPress(pinInput);
      await tester.pumpAndSettle();

      expect(editableText.selectionOverlay?.handlesAreVisible, isNot(true));

      await tester.tap(find.text("Paste"));
      await tester.pumpAndSettle();

      expect(controller.text, "126543");
      expect(completedValue, "126543");
    },
  );

  testWidgets("PinInputComponent keeps text field semantics", (tester) async {
    final semantics = tester.ensureSemantics();
    final controller = TextEditingController(text: "12");
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _wrap(PinInputComponent(controller: controller, semanticLabel: "Code")),
    );

    expect(
      tester.getSemantics(find.byType(EditableText)),
      isSemantics(
        label: "Code",
        isTextField: true,
        isEnabled: true,
        hasTapAction: true,
        maxValueLength: 6,
        currentValueLength: 2,
      ),
    );
    semantics.dispose();
  });
}

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: ComponentTheme.lightTheme(),
    home: Scaffold(body: Center(child: child)),
  );
}
