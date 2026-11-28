class Book {
  final String id;
  final String title;
  final String author;
  final String category;
  final String location;
  final int availableCopies;
  final String description;
  final String coverImage;
  final int borrowCount;
  final int pricePerDay; // Giá thuê theo ngày (VNĐ)

  Book({
    required this.id,
    required this.title,
    required this.author,
    required this.category,
    required this.location,
    required this.availableCopies,
    this.description = '',
    this.coverImage = '',
    this.borrowCount = 0,
    this.pricePerDay = 5000,
  });

  factory Book.fromMap(Map<String, dynamic> data, String documentId) {
    final rawCopies = data['availableCopies'];
    int copies = 0;
    if (rawCopies is num) {
      copies = rawCopies.toInt();
    } else if (rawCopies != null) {
      copies = int.tryParse(rawCopies.toString()) ?? 0;
    }

    final rawBorrowCount = data['borrowCount'];
    int count = 0;
    if (rawBorrowCount is num) {
      count = rawBorrowCount.toInt();
    } else if (rawBorrowCount != null) {
      count = int.tryParse(rawBorrowCount.toString()) ?? 0;
    }

    final rawPrice = data['pricePerDay'];
    int price = 5000;
    if (rawPrice is num) {
      price = rawPrice.toInt();
    } else if (rawPrice != null) {
      price = int.tryParse(rawPrice.toString()) ?? 5000;
    }

    return Book(
      id: documentId,
      title: data['title']?.toString() ?? '',
      author: data['author']?.toString() ?? '',
      category: data['category']?.toString() ?? 'Khác',
      location: data['location']?.toString() ?? '',
      availableCopies: copies,
      description: data['description']?.toString() ?? '',
      coverImage: data['coverImage']?.toString() ?? '',
      borrowCount: count,
      pricePerDay: price,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'author': author,
      'category': category,
      'location': location,
      'availableCopies': availableCopies,
      'description': description,
      'coverImage': coverImage,
      'borrowCount': borrowCount,
      'pricePerDay': pricePerDay,
    };
  }
}
