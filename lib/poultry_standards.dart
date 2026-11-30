// lib/poultry_standards.dart
// Updated with Standard FCR tables (Bangladesh practical targets)

enum GrowthStatus { ahead, onTarget, behind }

enum FcrStatus { excellent, good, average, poor }

class StandardBenchmarkEvaluation {
  final double targetWeightGrams;
  final String breedBenchmarkName;
  final double diffGrams;
  final double diffPercent;
  final GrowthStatus status;
  final String advice;
  final int colorHex;

  StandardBenchmarkEvaluation({
    required this.targetWeightGrams,
    required this.breedBenchmarkName,
    required this.diffGrams,
    required this.diffPercent,
    required this.status,
    required this.advice,
    required this.colorHex,
  });
}

class FcrEvaluation {
  final double standardFcr;
  final double actualFcr;
  final double diff; // actual - standard (positive = worse)
  final FcrStatus status;
  final String label;
  final String advice;
  final int colorHex;
  final String benchmarkName;

  FcrEvaluation({
    required this.standardFcr,
    required this.actualFcr,
    required this.diff,
    required this.status,
    required this.label,
    required this.advice,
    required this.colorHex,
    required this.benchmarkName,
  });
}

class PoultryStandardsService {
  /// ওজন মূল্যায়ন (আগের মতো)
  static StandardBenchmarkEvaluation evaluate({
    required String? productionType,
    required String? productionCategory,
    required String? breed,
    required int ageDays,
    required double actualWeightKg,
  }) {
    final catLower = (productionCategory ?? '').toLowerCase();
    final breedLower = (breed ?? '').toLowerCase();
    final typeLower = (productionType ?? '').toLowerCase();

    String benchmarkName = 'Broiler (Cobb 500 / Ross 308)';
    Map<int, double> milestones = PoultryStandards.broilerMilestones;

    if (catLower.contains('sonali') ||
        breedLower.contains('sonali') ||
        typeLower.contains('sonali')) {
      benchmarkName = 'Sonali Standard';
      milestones = PoultryStandards.sonaliMilestones;
    } else if (catLower.contains('layer') ||
        breedLower.contains('layer') ||
        typeLower.contains('layer') ||
        typeLower.contains('egg')) {
      benchmarkName = 'Commercial Layer';
      milestones = PoultryStandards.layerMilestones;
    } else if (catLower.contains('broiler') ||
        breedLower.contains('broiler') ||
        breedLower.contains('cobb') ||
        breedLower.contains('ross') ||
        breedLower.contains('hubbard') ||
        typeLower.contains('meat')) {
      benchmarkName = 'Broiler (Cobb 500 / Ross 308)';
      milestones = PoultryStandards.broilerMilestones;
    }

    double targetGrams = _interpolate(milestones, ageDays);

    final double actualGrams = actualWeightKg * 1000.0;
    final double diffGrams =
        targetGrams > 0 ? (actualGrams - targetGrams) : 0.0;
    final double diffPercent =
        targetGrams > 0 ? (diffGrams / targetGrams) * 100.0 : 0.0;

    GrowthStatus status = GrowthStatus.onTarget;
    String advice = 'Growth is normal and on track.';
    int colorHex = 0xFF1565C0;

    if (diffPercent >= 5.0) {
      status = GrowthStatus.ahead;
      advice = 'Flock growth is above standard!';
      colorHex = 0xFF2E7D32;
    } else if (diffPercent <= -5.0) {
      status = GrowthStatus.behind;
      advice = 'Flock is lagging behind target. Check feed and health.';
      colorHex = 0xFFC62828;
    }

    return StandardBenchmarkEvaluation(
      targetWeightGrams: double.parse(targetGrams.toStringAsFixed(1)),
      breedBenchmarkName: benchmarkName,
      diffGrams: double.parse(diffGrams.toStringAsFixed(1)),
      diffPercent: double.parse(diffPercent.toStringAsFixed(1)),
      status: status,
      advice: advice,
      colorHex: colorHex,
    );
  }

  /// Standard FCR মূল্যায়ন
  static FcrEvaluation evaluateFcr({
    required String? productionType,
    required String? productionCategory,
    required String? breed,
    required int ageDays,
    required double actualFcr,
  }) {
    final catLower = (productionCategory ?? '').toLowerCase();
    final breedLower = (breed ?? '').toLowerCase();
    final typeLower = (productionType ?? '').toLowerCase();

    String benchmarkName = 'Broiler Standard';
    Map<int, double> fcrTable = PoultryStandards.broilerFcr;

    if (catLower.contains('sonali') ||
        breedLower.contains('sonali') ||
        typeLower.contains('sonali')) {
      benchmarkName = 'Sonali Standard';
      fcrTable = PoultryStandards.sonaliFcr;
    } else if (catLower.contains('layer') ||
        breedLower.contains('layer') ||
        typeLower.contains('layer') ||
        typeLower.contains('egg')) {
      benchmarkName = 'Layer (growing phase)';
      fcrTable = PoultryStandards.layerFcr;
    }

    final standardFcr = _interpolate(fcrTable, ageDays);
    final diff = actualFcr - standardFcr;

    FcrStatus status;
    String label;
    String advice;
    int colorHex;

    // Lower FCR is better
    if (diff <= -0.10) {
      status = FcrStatus.excellent;
      label = 'Excellent';
      advice = 'FCR স্ট্যান্ডার্ডের চেয়ে ভালো! অসাধারণ পারফরম্যান্স।';
      colorHex = 0xFF2E7D32;
    } else if (diff <= 0.05) {
      status = FcrStatus.good;
      label = 'Good';
      advice = 'FCR লক্ষ্যমাত্রার কাছাকাছি। ভালো চলছে।';
      colorHex = 0xFF388E3C;
    } else if (diff <= 0.20) {
      status = FcrStatus.average;
      label = 'Average';
      advice = 'FCR একটু বেশি। খাবারের অপচয়, রোগ বা ব্যবস্থাপনা চেক করুন।';
      colorHex = 0xFFF9A825;
    } else {
      status = FcrStatus.poor;
      label = 'Needs Improvement';
      advice =
          'FCR স্ট্যান্ডার্ডের চেয়ে অনেক বেশি। খাদ্য, স্বাস্থ্য ও ঘরের অবস্থা দ্রুত পরীক্ষা করুন।';
      colorHex = 0xFFC62828;
    }

    return FcrEvaluation(
      standardFcr: double.parse(standardFcr.toStringAsFixed(3)),
      actualFcr: double.parse(actualFcr.toStringAsFixed(3)),
      diff: double.parse(diff.toStringAsFixed(3)),
      status: status,
      label: label,
      advice: advice,
      colorHex: colorHex,
      benchmarkName: benchmarkName,
    );
  }

  static double _interpolate(Map<int, double> table, int ageDays) {
    if (ageDays < 0) return 0;
    final days = table.keys.toList()..sort();
    if (days.isEmpty) return 0;
    if (ageDays <= days.first) return table[days.first]!;
    if (ageDays >= days.last) return table[days.last]!;

    int lower = days.first;
    int upper = days.last;
    for (int i = 0; i < days.length - 1; i++) {
      if (ageDays >= days[i] && ageDays <= days[i + 1]) {
        lower = days[i];
        upper = days[i + 1];
        break;
      }
    }
    final lowerVal = table[lower]!;
    final upperVal = table[upper]!;
    final fraction = (ageDays - lower) / (upper - lower);
    return lowerVal + fraction * (upperVal - lowerVal);
  }
}

class PoultryStandards {
  // ---------- Weight milestones (grams) ----------
  static const Map<int, double> broilerMilestones = {
    0: 42,
    7: 190,
    14: 480,
    21: 950,
    28: 1550,
    35: 2200,
    42: 2850,
  };

  static const Map<int, double> sonaliMilestones = {
    0: 32,
    7: 65,
    14: 120,
    21: 200,
    28: 310,
    35: 440,
    42: 590,
    49: 750,
    56: 880,
    63: 1000,
    70: 1100,
  };

  static const Map<int, double> layerMilestones = {
    0: 36,
    7: 70,
    14: 125,
    21: 200,
    28: 300,
    35: 410,
    42: 530,
    56: 800,
    70: 1050,
    84: 1260,
    112: 1550,
    140: 1800,
  };

  // ---------- Standard Cumulative FCR (Bangladesh practical) ----------
  // Broiler: good commercial target (Cobb / Ross / Hubbard similar)
  static const Map<int, double> broilerFcr = {
    7: 1.00,
    14: 1.20,
    21: 1.35,
    28: 1.48,
    35: 1.58,
    42: 1.70,
  };

  // Sonali: slower growth → higher FCR
  static const Map<int, double> sonaliFcr = {
    14: 1.80,
    21: 2.10,
    28: 2.35,
    35: 2.50,
    42: 2.65,
    49: 2.80,
    56: 2.95,
    63: 3.10,
    70: 3.25,
  };

  // Layer growing phase (until \~16-18 weeks)
  static const Map<int, double> layerFcr = {
    14: 1.70,
    28: 2.40,
    42: 2.90,
    56: 3.30,
    70: 3.70,
    84: 4.10,
    112: 4.60,
  };

  static double? getStandardWeight({
    required int ageInDays,
    required String? category,
    required String? breed,
  }) {
    if (ageInDays < 0) return null;
    final ev = PoultryStandardsService.evaluate(
      productionType: null,
      productionCategory: category,
      breed: breed,
      ageDays: ageInDays,
      actualWeightKg: 0,
    );
    return ev.targetWeightGrams;
  }

  static WeightEvaluation evaluate({
    required double actualWeight,
    required double standardWeight,
  }) {
    if (standardWeight <= 0) {
      return WeightEvaluation(
        diffGrams: 0,
        diffPercent: 0,
        status: 'No Standard',
        colorHex: 0xFF757575,
        advice: 'কোনো স্ট্যান্ডার্ড পাওয়া যায়নি',
      );
    }

    final diffGrams = actualWeight - standardWeight;
    final diffPercent = (diffGrams / standardWeight) * 100;

    if (diffPercent >= 5.0) {
      return WeightEvaluation(
        diffGrams: diffGrams,
        diffPercent: diffPercent,
        status: 'Ahead (+)',
        colorHex: 0xFF2E7D32,
        advice: 'পাখির বৃদ্ধি আদর্শের চেয়ে চমৎকার!',
      );
    } else if (diffPercent <= -5.0) {
      return WeightEvaluation(
        diffGrams: diffGrams,
        diffPercent: diffPercent,
        status: 'Lagging (-)',
        colorHex: 0xFFC62828,
        advice: 'আদর্শের চেয়ে পিছিয়ে; খাদ্য ও স্বাস্থ্য পরীক্ষা করুন।',
      );
    } else {
      return WeightEvaluation(
        diffGrams: diffGrams,
        diffPercent: diffPercent,
        status: 'On Target (±5%)',
        colorHex: 0xFF1565C0,
        advice: 'বৃদ্ধির হার স্বাভাবিক সীমার মধ্যে রয়েছে।',
      );
    }
  }
}

class WeightEvaluation {
  final double diffGrams;
  final double diffPercent;
  final String status;
  final int colorHex;
  final String advice;

  WeightEvaluation({
    required this.diffGrams,
    required this.diffPercent,
    required this.status,
    required this.colorHex,
    required this.advice,
  });
}
