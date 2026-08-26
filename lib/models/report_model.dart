class ReportModel {
  final String id;
  final String animalId;
  final String animalSpecies;
  final String animalTagNumber;
  final String ownerId;
  final String ownerName;
  final String district;
  final List<String> symptoms;
  final String description;
  final int affectedAnimals;
  final double latitude;
  final double longitude;
  final String status;
  final DateTime createdAt;

  ReportModel({
    required this.id,
    required this.animalId,
    required this.animalSpecies,
    required this.animalTagNumber,
    required this.ownerId,
    required this.ownerName,
    required this.district,
    required this.symptoms,
    required this.description,
    required this.affectedAnimals,
    required this.latitude,
    required this.longitude,
    required this.status,
    required this.createdAt,
  });

  factory ReportModel.fromMap(Map<String, dynamic> data, String id) {
    return ReportModel(
      id: id,
      animalId: data['animalId'] ?? '',
      animalSpecies: data['animalSpecies'] ?? '',
      animalTagNumber: data['animalTagNumber'] ?? '',
      ownerId: data['ownerId'] ?? '',
      ownerName: data['ownerName'] ?? '',
      district: data['district'] ?? '',
      symptoms: List<String>.from(data['symptoms'] ?? []),
      description: data['description'] ?? '',
      affectedAnimals: data['affectedAnimals'] ?? 1,
      latitude: (data['latitude'] ?? 0).toDouble(),
      longitude: (data['longitude'] ?? 0).toDouble(),
      status: data['status'] ?? 'Pending',
      createdAt: data['createdAt']?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'animalId': animalId,
      'animalSpecies': animalSpecies,
      'animalTagNumber': animalTagNumber,
      'ownerId': ownerId,
      'ownerName': ownerName,
      'district': district,
      'symptoms': symptoms,
      'description': description,
      'affectedAnimals': affectedAnimals,
      'latitude': latitude,
      'longitude': longitude,
      'status': status,
      'createdAt': createdAt,
    };
  }
}