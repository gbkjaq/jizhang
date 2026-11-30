import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ledger_flutter/models/bill_item.dart';
import 'package:ledger_flutter/utils/chart_stats.dart';
import 'package:ledger_flutter/widgets/chart_type_selector.dart';

BillItem _bill({
  required String id,
  required String type,
  required double amount,
  required String date,
}) {
  return BillItem(
    id: id,
    type: type,
    amount: amount,
    category: '测试',
    note: '',
    date: date,
    sortAt: date,
    iconId: 0,
    createdAt: date,
    updatedAt: date,
  );
}

void main() {
  test('income contributes positively to net amount', () {
    final bill = _bill(
      id: 'i1',
      type: 'income',
      amount: 100,
      date: '2026-11-30 10:00:00',
    );
    expect(bill.netAmount, 100);
  });

  test('positive expense subtracts from net amount', () {
    final bill = _bill(
      id: 'e1',
      type: 'expense',
      amount: 30,
      date: '2026-11-30 10:00:00',
    );
    expect(bill.netAmount, -30);
  });

  test('negative expense refund adds to net amount', () {
    final bill = _bill(
      id: 'r1',
      type: 'expense',
      amount: -30,
      date: '2026-11-30 10:00:00',
    );
    expect(bill.netAmount, 30);
  });

  test('balance chart bounds allow negative minY', () {
    final bounds = chartYBounds(const [70, -30, 0], allowNegative: true);
    expect(bounds.minY, lessThan(0));
    expect(bounds.maxY, greaterThan(0));
    expect(bounds.hasData, isTrue);
  });

  test('income and expense chart bounds keep minY at zero', () {
    final bounds = chartYBounds(const [30, 70]);
    expect(bounds.minY, 0);
    expect(bounds.hasData, isTrue);
  });

  test('signed amount text marks positive and negative values', () {
    expect(signedAmountText(100), '+100');
    expect(signedAmountText(-30), '-30');
  });

  test('balance spot shows every bill instead of only top three', () {
    final bills = [
      _bill(id: 'i', type: 'income', amount: 100, date: '2026-11-30 09:00:00'),
      _bill(id: 'e', type: 'expense', amount: 30, date: '2026-11-30 10:00:00'),
      _bill(id: 'r', type: 'expense', amount: -5, date: '2026-11-30 11:00:00'),
    ];
    final all = billsForChartSpot(
      bills: bills,
      datePrefix: '2026-11-30',
      limitToTop3: false,
    );
    expect(all, hasLength(3));
    expect(all.map((b) => b.netAmount), contains(100));
    expect(all.map((b) => b.netAmount), contains(-30));
    expect(all.map((b) => b.netAmount), contains(5));
  });

  test('balance mode hides the category ranking', () {
    expect(shouldShowRanking('balance'), isFalse);
    expect(shouldShowRanking('income'), isTrue);
    expect(shouldShowRanking('expense'), isTrue);
  });

  testWidgets('chart type selector offers three buttons and reports balance',
      (tester) async {
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChartTypeSelector(
            value: 'expense',
            onChanged: (value) => selected = value,
          ),
        ),
      ),
    );

    expect(find.text('收入'), findsOneWidget);
    expect(find.text('支出'), findsOneWidget);
    expect(find.text('结余'), findsOneWidget);

    await tester.tap(find.text('结余'));
    await tester.pumpAndSettle();
    expect(selected, 'balance');
  });
}
