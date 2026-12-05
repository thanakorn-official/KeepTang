import 'package:cloud_firestore/cloud_firestore.dart';

class MemberDataService {
  MemberDataService._();

  static const _transactionBatchSize = 400;

  static Future<void> deleteForUser(String uid) async {
    final userDocument =
        FirebaseFirestore.instance.collection('users').doc(uid);
    final transactions = userDocument.collection('transactions');

    while (true) {
      final page = await transactions.limit(_transactionBatchSize).get();
      if (page.docs.isEmpty) break;

      final batch = FirebaseFirestore.instance.batch();
      for (final transaction in page.docs) {
        batch.delete(transaction.reference);
      }
      await batch.commit();
    }

    final finalBatch = FirebaseFirestore.instance.batch()
      ..delete(userDocument.collection('settings').doc('preferences'))
      ..delete(userDocument);
    await finalBatch.commit();
  }
}
