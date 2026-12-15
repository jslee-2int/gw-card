class AppUser {
  final int id;
  final String username;
  final String name;

  AppUser({required this.id, required this.username, required this.name});

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
    id: j['id'] as int,
    username: j['username'] as String,
    name: (j['name'] ?? '') as String,
  );
}

class CorporateCard {
  final int id;
  final String name;
  final String issuer;
  final String last4;

  CorporateCard({
    required this.id,
    required this.name,
    required this.issuer,
    required this.last4,
  });

  factory CorporateCard.fromJson(Map<String, dynamic> j) => CorporateCard(
    id: j['id'] as int,
    name: (j['name'] ?? '') as String,
    issuer: (j['issuer'] ?? '') as String,
    last4: (j['last4'] ?? '') as String,
  );

  String get label => last4.isEmpty ? name : '$name (…$last4)';
}

class CardTransaction {
  final int id;
  final DateTime usedDate;
  final String merchant;
  final String itemName;
  final int totalAmount;
  final int supplyValue;
  final int taxAmount;
  final bool isForeign;
  final double? usdAmount;
  final String remarks;
  final CorporateCard? card;
  final String author;
  final bool isMine;
  final String? receiptUrl;

  CardTransaction({
    required this.id,
    required this.usedDate,
    required this.merchant,
    required this.itemName,
    required this.totalAmount,
    required this.supplyValue,
    required this.taxAmount,
    required this.isForeign,
    required this.usdAmount,
    required this.remarks,
    required this.card,
    required this.author,
    required this.isMine,
    required this.receiptUrl,
  });

  factory CardTransaction.fromJson(Map<String, dynamic> j) => CardTransaction(
    id: j['id'] as int,
    usedDate: DateTime.parse(j['used_date'] as String),
    merchant: (j['merchant'] ?? '') as String,
    itemName: (j['item_name'] ?? '') as String,
    totalAmount: j['total_amount'] as int,
    supplyValue: j['supply_value'] as int,
    taxAmount: j['tax_amount'] as int,
    isForeign: (j['is_foreign'] ?? false) as bool,
    usdAmount: (j['usd_amount'] as num?)?.toDouble(),
    remarks: (j['remarks'] ?? '') as String,
    card: j['card'] == null
        ? null
        : CorporateCard.fromJson(j['card'] as Map<String, dynamic>),
    author: (j['author'] ?? '') as String,
    isMine: (j['is_mine'] ?? false) as bool,
    receiptUrl: j['receipt_url'] as String?,
  );
}

class TransactionPage {
  final List<CardTransaction> results;
  final int page;
  final int numPages;
  final int count;

  TransactionPage({
    required this.results,
    required this.page,
    required this.numPages,
    required this.count,
  });

  factory TransactionPage.fromJson(Map<String, dynamic> j) => TransactionPage(
    results: (j['results'] as List)
        .map((e) => CardTransaction.fromJson(e as Map<String, dynamic>))
        .toList(),
    page: j['page'] as int,
    numPages: j['num_pages'] as int,
    count: j['count'] as int,
  );
}

/// 등록 폼 값. 서버 CardTransactionForm 필드 이름과 같다.
class TransactionDraft {
  int? cardId;
  DateTime? usedDate;
  String merchant;
  String itemName;
  int? totalAmount;
  bool isForeign;
  double? usdAmount;
  double? exchangeRate;
  String remarks;

  TransactionDraft({
    this.cardId,
    this.usedDate,
    this.merchant = '',
    this.itemName = '',
    this.totalAmount,
    this.isForeign = false,
    this.usdAmount,
    this.exchangeRate,
    this.remarks = '',
  });

  factory TransactionDraft.fromJson(Map<String, dynamic> j) => TransactionDraft(
    cardId: j['corporate_card'] as int?,
    usedDate: j['used_date'] == null
        ? null
        : DateTime.tryParse(j['used_date'] as String),
    merchant: (j['merchant'] ?? '') as String,
    itemName: (j['item_name'] ?? '') as String,
    totalAmount: j['total_amount'] as int?,
    isForeign: (j['is_foreign'] ?? false) as bool,
    usdAmount: (j['usd_amount'] as num?)?.toDouble(),
    exchangeRate: (j['exchange_rate'] as num?)?.toDouble(),
    remarks: (j['remarks'] ?? '') as String,
  );
}

class ExtractResult {
  final TransactionDraft draft;
  final List<String> notes;
  final List<String> itemSuggestions;
  final List<CardTransaction> possibleDuplicates;

  ExtractResult({
    required this.draft,
    required this.notes,
    required this.itemSuggestions,
    required this.possibleDuplicates,
  });

  factory ExtractResult.fromJson(Map<String, dynamic> j) => ExtractResult(
    draft: TransactionDraft.fromJson(j['draft'] as Map<String, dynamic>),
    notes: ((j['notes'] ?? []) as List).map((e) => e.toString()).toList(),
    itemSuggestions: ((j['item_suggestions'] ?? []) as List)
        .map((e) => e.toString())
        .toList(),
    possibleDuplicates: ((j['possible_duplicates'] ?? []) as List)
        .map((e) => CardTransaction.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

/// 로그인 응답: 토큰을 받았거나, 2단계 인증이 필요하다.
class LoginResult {
  final String? token;
  final AppUser? user;
  final String? challenge;

  LoginResult({this.token, this.user, this.challenge});

  bool get needsTwoFactor => challenge != null;
}
