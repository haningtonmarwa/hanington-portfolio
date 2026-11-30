import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:most_portfolio/main.dart';

void main() {
  testWidgets('shows portfolio sections before Firebase is configured', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(const PortfolioApp(firebaseReady: false));

    expect(find.text('Hire me on Fiverr'), findsOneWidget);
    expect(find.text('SELECTED PROJECTS'), findsOneWidget);
    expect(find.text('WHAT I BRING'), findsOneWidget);
    expect(find.text('HAVE A PROJECT IN MIND?'), findsOneWidget);
    expect(
      find.text(
        'Portfolio media will appear here after Firebase is configured and projects are uploaded.',
      ),
      findsOneWidget,
    );
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  testWidgets('offers selecting portfolio media from device storage', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: UploadProjectDialog())),
    );

    expect(find.text('Browse image or video'), findsOneWidget);
    expect(find.textContaining('including internal storage'), findsOneWidget);
  });
}
