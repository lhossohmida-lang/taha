import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../../../reports/presentation/providers/reports_provider.dart';
import '../../data/ai_service.dart';

final apiKeyProvider = NotifierProvider<ApiKeyNotifier, String>(() => ApiKeyNotifier());

class ApiKeyNotifier extends Notifier<String> {
  @override
  String build() => '';
  void updateKey(String key) => state = key;
}

final aiChatProvider = NotifierProvider<AIChatNotifier, List<Map<String, String>>>(() {
  return AIChatNotifier();
});

class AIChatNotifier extends Notifier<List<Map<String, String>>> {
  @override
  List<Map<String, String>> build() {
    _loadApiKey();
    return [{'role': 'assistant', 'content': 'مرحباً! أنا مساعدك الذكي. كيف يمكنني مساعدتك في إدارة المتجر اليوم؟'}];
  }

  Future<void> _loadApiKey() async {
    final prefs = await SharedPreferences.getInstance();
    final key = prefs.getString('ai_api_key') ?? '';
    ref.read(apiKeyProvider.notifier).updateKey(key);
  }

  Future<void> saveApiKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ai_api_key', key);
    ref.read(apiKeyProvider.notifier).updateKey(key);
  }

  Future<void> sendMessage(String message) async {
    if (message.trim().isEmpty) return;
    
    final apiKey = ref.read(apiKeyProvider);
    if (apiKey.isEmpty) {
      state = [...state, {'role': 'user', 'content': message}, {'role': 'assistant', 'content': 'يرجى إدخال مفتاح API في الإعدادات أولاً.'}];
      return;
    }

    state = [...state, {'role': 'user', 'content': message}];
    
    try {
      // Gather real-time context
      final systemPrompt = await ref.read(aiServiceProvider).gatherStoreContext();

      final response = await http.post(
        Uri.parse('https://openrouter.ai/api/v1/chat/completions'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $apiKey',
          'HTTP-Referer': 'https://taha-boutique.com',
          'X-Title': 'Taha Boutique POS',
        },
        body: jsonEncode({
          'model': 'openai/gpt-oss-20b:free', // Reverted to user requested model
          'messages': [
            {'role': 'system', 'content': systemPrompt},
            ...state.where((m) => m['role'] != 'system'), // exclude previous system prompts if any
          ],
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(utf8.decode(response.bodyBytes));
        final reply = data['choices'][0]['message']['content'].toString();
        state = [...state, {'role': 'assistant', 'content': reply}];
      } else {
        final errorMsg = response.body.isNotEmpty ? response.body : '';
        state = [...state, {'role': 'assistant', 'content': 'عذراً، حدث خطأ في الاتصال بالذكاء الاصطناعي. (الكود: ${response.statusCode}) $errorMsg'}];
      }
    } catch (e) {
      state = [...state, {'role': 'assistant', 'content': 'تعذر الاتصال. تأكد من اتصال الإنترنت وصلاحية مفتاح API.'}];
    }
  }
}
