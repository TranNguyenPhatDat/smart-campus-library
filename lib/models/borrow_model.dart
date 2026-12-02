import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';

class BorrowRecord {
  final String id;
  final String orderCode; // Mã đơn riêng (ví dụ: DH-84920)
  final String userId;
  final String bookId;
  final String bookTitle;
  final String studentName;
  final String studentId;
  final DateTime borrowDate;
  final DateTime dueDate;
  final String status;

  // Pricing, Late Fee & Payment Fields
  final int pricePerDay;
  final int rentalDays;
  final int totalRentalFee;
  final int lateFeePerDay;
  final bool isPaid;
  final String paymentMethod;
  final DateTime? paidAt;

  // Delivery & Order Status Fields
  final String receiverName;
  final String receiverPhone;
  final String deliveryAddress;
  final String orderStatus; // 'Đã tiếp nhận', 'Đã bàn giao DVVC', 'Đã giao', 'Đã trả'

  // Complaint Fields
  final bool hasComplaint;
  final String complaintStatus; // 'Đã tiếp nhận', 'Đang xử lý', 'Đã xử lý', 'Từ chối xử lý'
  final String complaintCategory;
  final String complaintDescription;
  final String complaintImage;
  final int bookQuantity;

  // Surcharge / Phụ thu Fields
  final bool hasSurcharge;
  final String surchargeReason; // 'Dơ sách', 'Ướt sách', 'Rách sách', 'Khác: ...'
  final int surchargeAmount;
  final String surchargeImage;
  final bool surchargePaid;
  final DateTime? surchargePaidAt;

  BorrowRecord({
    required this.id,
    required this.orderCode,
    required this.userId,
    required this.bookId,
    required this.bookTitle,
    required this.studentName,
    required this.studentId,
    required this.borrowDate,
    required this.dueDate,
    required this.status,
    this.pricePerDay = 5000,
    this.rentalDays = 7,
    this.totalRentalFee = 35000,
    this.lateFeePerDay = 10000,
    this.isPaid = false,
    this.paymentMethod = 'Chưa thanh toán',
    this.paidAt,
    this.receiverName = '',
    this.receiverPhone = '',
    this.deliveryAddress = '',
    this.orderStatus = 'Đã tiếp nhận',
    this.hasComplaint = false,
    this.complaintStatus = '',
    this.complaintCategory = '',
    this.complaintDescription = '',
    this.complaintImage = '',
    this.bookQuantity = 1,
    this.hasSurcharge = false,
    this.surchargeReason = '',
    this.surchargeAmount = 0,
    this.surchargeImage = '',
    this.surchargePaid = false,
    this.surchargePaidAt,
  });

  // Tính số ngày trễ hạn
  int calculateOverdueDays([DateTime? checkDate]) {
    final now = checkDate ?? DateTime.now();
    if (now.isAfter(dueDate)) {
      return now.difference(dueDate).inDays;
    }
    return 0;
  }

  // Tính phí phạt trễ hạn
  int calculateLateFee([DateTime? checkDate]) {
    return calculateOverdueDays(checkDate) * lateFeePerDay;
  }

  // Tính tổng số tiền (Tiền thuê + Phí phạt trễ)
  int calculateTotalAmount([DateTime? checkDate]) {
    return totalRentalFee + calculateLateFee(checkDate);
  }

  factory BorrowRecord.fromMap(Map<String, dynamic> data, String documentId) {
    DateTime parseDate(dynamic val) {
      if (val is Timestamp) return val.toDate();
      if (val is DateTime) return val;
      if (val is int) return DateTime.fromMillisecondsSinceEpoch(val);
      if (val is String) return DateTime.tryParse(val) ?? DateTime.now();
      return DateTime.now();
    }

    int parseInt(dynamic val, int defaultValue) {
      if (val is num) return val.toInt();
      if (val != null) return int.tryParse(val.toString()) ?? defaultValue;
      return defaultValue;
    }

    final price = parseInt(data['pricePerDay'], 5000);
    final days = parseInt(data['rentalDays'], 7);
    final calculatedFee = price * days;
    final totalFee = parseInt(data['totalRentalFee'], calculatedFee);
    final lateFeeRate = parseInt(data['lateFeePerDay'], 10000);

    final statusVal = data['status']?.toString() ?? 'Đang mượn';
    String defaultOrderStatus = 'Đã tiếp nhận';
    if (statusVal == 'Đã trả' || statusVal == 'returned') {
      defaultOrderStatus = 'Đã trả';
    }

    final rName = data['receiverName']?.toString() ?? data['studentName']?.toString() ?? '';

    final codeFromData = data['orderCode']?.toString().trim() ?? '';
    final defaultCode = 'DH-${documentId.substring(0, min(6, documentId.length)).toUpperCase()}';
    final orderCode = codeFromData.isNotEmpty ? codeFromData : defaultCode;

    return BorrowRecord(
      id: documentId,
      orderCode: orderCode,
      userId: data['userId']?.toString() ?? '',
      bookId: data['bookId']?.toString() ?? '',
      bookTitle: data['bookTitle']?.toString() ?? '',
      studentName: data['studentName']?.toString() ?? '',
      studentId: data['studentId']?.toString() ?? '',
      borrowDate: parseDate(data['borrowDate']),
      dueDate: parseDate(data['dueDate']),
      status: statusVal,
      pricePerDay: price,
      rentalDays: days,
      totalRentalFee: totalFee,
      lateFeePerDay: lateFeeRate,
      isPaid: data['isPaid'] == true,
      paymentMethod: data['paymentMethod']?.toString() ?? 'Chưa thanh toán',
      paidAt: data['paidAt'] != null ? parseDate(data['paidAt']) : null,
      receiverName: rName,
      receiverPhone: data['receiverPhone']?.toString() ?? '',
      deliveryAddress: data['deliveryAddress']?.toString() ?? '',
      orderStatus: data['orderStatus']?.toString() ?? defaultOrderStatus,
      hasComplaint: data['hasComplaint'] == true,
      complaintStatus: data['complaintStatus']?.toString() ?? '',
      complaintCategory: data['complaintCategory']?.toString() ?? '',
      complaintDescription: data['complaintDescription']?.toString() ?? '',
      complaintImage: data['complaintImage']?.toString() ?? '',
      bookQuantity: parseInt(data['bookQuantity'], 1),
      hasSurcharge: data['hasSurcharge'] == true,
      surchargeReason: data['surchargeReason']?.toString() ?? '',
      surchargeAmount: parseInt(data['surchargeAmount'], 0),
      surchargeImage: data['surchargeImage']?.toString() ?? '',
      surchargePaid: data['surchargePaid'] == true,
      surchargePaidAt: data['surchargePaidAt'] != null ? parseDate(data['surchargePaidAt']) : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'orderCode': orderCode,
      'userId': userId,
      'bookId': bookId,
      'bookTitle': bookTitle,
      'studentName': studentName,
      'studentId': studentId,
      'borrowDate': Timestamp.fromDate(borrowDate),
      'dueDate': Timestamp.fromDate(dueDate),
      'status': status,
      'pricePerDay': pricePerDay,
      'rentalDays': rentalDays,
      'totalRentalFee': totalRentalFee,
      'lateFeePerDay': lateFeePerDay,
      'isPaid': isPaid,
      'paymentMethod': paymentMethod,
      'paidAt': paidAt != null ? Timestamp.fromDate(paidAt!) : null,
      'receiverName': receiverName,
      'receiverPhone': receiverPhone,
      'deliveryAddress': deliveryAddress,
      'orderStatus': orderStatus,
      'hasComplaint': hasComplaint,
      'complaintStatus': complaintStatus,
      'complaintCategory': complaintCategory,
      'complaintDescription': complaintDescription,
      'complaintImage': complaintImage,
      'bookQuantity': bookQuantity,
      'hasSurcharge': hasSurcharge,
      'surchargeReason': surchargeReason,
      'surchargeAmount': surchargeAmount,
      'surchargeImage': surchargeImage,
      'surchargePaid': surchargePaid,
      'surchargePaidAt': surchargePaidAt != null ? Timestamp.fromDate(surchargePaidAt!) : null,
    };
  }
}

class ComplaintRecord {
  final String id;
  final String orderId;
  final String orderCode;
  final String userId;
  final String userName;
  final String userPhone; // Số điện thoại khách hàng
  final String bookTitle;
  final int bookQuantity;
  final String category; // 'Sách hư', 'Sai sách', 'Khác'
  final String description;
  final String imageUrl;
  final String status; // 'Đã tiếp nhận', 'Đang xử lý', 'Đã xử lý', 'Từ chối xử lý'
  final DateTime createdAt;

  ComplaintRecord({
    required this.id,
    required this.orderId,
    required this.orderCode,
    required this.userId,
    required this.userName,
    this.userPhone = '',
    required this.bookTitle,
    required this.bookQuantity,
    required this.category,
    required this.description,
    this.imageUrl = '',
    this.status = 'Đã tiếp nhận',
    required this.createdAt,
  });

  factory ComplaintRecord.fromMap(Map<String, dynamic> data, String documentId) {
    DateTime parseDate(dynamic val) {
      if (val is Timestamp) return val.toDate();
      if (val is DateTime) return val;
      if (val is int) return DateTime.fromMillisecondsSinceEpoch(val);
      if (val is String) return DateTime.tryParse(val) ?? DateTime.now();
      return DateTime.now();
    }

    final phone = data['userPhone']?.toString().isNotEmpty == true
        ? data['userPhone'].toString()
        : (data['receiverPhone']?.toString() ?? '');

    return ComplaintRecord(
      id: documentId,
      orderId: data['orderId']?.toString() ?? '',
      orderCode: data['orderCode']?.toString() ?? '',
      userId: data['userId']?.toString() ?? '',
      userName: data['userName']?.toString() ?? 'Khách hàng',
      userPhone: phone,
      bookTitle: data['bookTitle']?.toString() ?? 'Chưa xác định',
      bookQuantity: (data['bookQuantity'] is num) ? (data['bookQuantity'] as num).toInt() : 1,
      category: data['category']?.toString() ?? 'Khác',
      description: data['description']?.toString() ?? '',
      imageUrl: data['imageUrl']?.toString() ?? '',
      status: data['status']?.toString() ?? 'Đã tiếp nhận',
      createdAt: parseDate(data['createdAt']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'orderId': orderId,
      'orderCode': orderCode,
      'userId': userId,
      'userName': userName,
      'userPhone': userPhone,
      'bookTitle': bookTitle,
      'bookQuantity': bookQuantity,
      'category': category,
      'description': description,
      'imageUrl': imageUrl,
      'status': status,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }
}
