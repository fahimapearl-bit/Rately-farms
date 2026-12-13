import '../services/ai_advisor_service.dart';
import 'manual_content.dart';

/// Which manual sections each AI screen actually needs.
///
/// Keys MUST exist in [kManualEn] — they are the docx heading numbers
/// produced by tools/gen_manual.py. Fallback below covers screens that
/// have no dedicated mapping (cloud summaries, layer performance, …).
const Map<AiScreen, List<String>> kManualSectionsForScreen =
    <AiScreen, List<String>>{
  AiScreen.general: <String>['1', '2', '4', '16', '20'],
  AiScreen.batchList: <String>[
    '5', '5.1', '5.2', '5.3', '5.4',
    '6', '6.1', '6.2', '6.3', '6.4', '6.5',
  ],
  AiScreen.batchDetail: <String>['7', '10', '11', '19'],
  AiScreen.dailyLog: <String>[
    '7', '7.1', '7.2', '7.3', '7.4', '7.5', '7.6', '7.7', '7.8',
    '8', '17',
  ],
  AiScreen.expense: <String>['11', '11.1', '11.2', '17'],
  AiScreen.marketPrice: <String>['12', '12.1', '12.2'],
  AiScreen.sales: <String>[
    '10', '10.1', '10.2', '10.3', '10.4', '10.5', '10.6', '10.7',
    '17',
  ],
};

/// Used when the active screen has no entry in [kManualSectionsForScreen].
const List<String> kManualFallbackSections = <String>['1', '2', '19'];

extension AiScreenContextManualFacts on AiScreenContext {
  /// Returns a copy of this context with the screen-relevant manual
  /// excerpt added to [AiScreenContext.facts]. The edge function merges
  /// client facts into its DATA block, so no server change is required
  /// for the text itself.
  AiScreenContext withManualFacts() {
    final keys =
        kManualSectionsForScreen[screen] ?? kManualFallbackSections;
    final excerpt = manualSectionsText(keys);
    if (excerpt.isEmpty) return this;
    return copyWith(
      facts: <String, dynamic>{
        ...facts,
        'app_manual_excerpt_en': excerpt,
        'app_manual_version': kManualMeta['document_version'] ?? '',
        'app_manual_last_reviewed': kManualMeta['last_reviewed'] ?? '',
      },
    );
  }
}
