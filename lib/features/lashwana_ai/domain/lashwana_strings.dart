/// The chat's language. The app sends [code] with every call, so the server's
/// replies, cards and forms come back in it (its side is
/// apps/lashwana_ai/services/language.py).
enum LashwanaLanguage {
  ml('ml', 'മലയാളം', 'മല'),
  en('en', 'English', 'EN');

  const LashwanaLanguage(this.code, this.label, this.short);

  final String code;

  /// Its name in itself, as the menu lists it.
  final String label;

  /// The same, short enough for the chat's header.
  final String short;

  /// Malayalam until the agent chooses otherwise.
  static const fallback = LashwanaLanguage.ml;

  static LashwanaLanguage fromCode(String? code) =>
      values.where((l) => l.code == code).firstOrNull ?? fallback;
}

/// What the assistant is doing while the agent waits.
enum LashwanaBusy { thinking, calculating, reading, identifying }

/// One topic of the "How to use" guide.
typedef LashwanaHelpText = ({String title, String body, List<String> examples});

/// Every word the app itself shows in the chat, in both languages. Insurance
/// abbreviations (IDV, NCB, OD, TP, RC) stay as agents write them.
class LashwanaStrings {
  const LashwanaStrings(this.language);

  final LashwanaLanguage language;

  static const english = LashwanaStrings(LashwanaLanguage.en);

  bool get _ml => language == LashwanaLanguage.ml;
  String _t(String en, String ml) => _ml ? ml : en;

  // Header.
  String get online => _t('Online', 'ഓൺലൈൻ');
  String get chatLanguage => _t('Chat language', 'ചാറ്റ് ഭാഷ');
  String get howToUse =>
      _t('How to use LashwanaAI', 'LashwanaAI എങ്ങനെ ഉപയോഗിക്കാം');
  String get minimiseChat => _t('Minimise chat', 'ചാറ്റ് ചെറുതാക്കുക');
  String get closeChat => _t('Close chat', 'ചാറ്റ് അടയ്ക്കുക');
  String busy(LashwanaBusy b) => switch (b) {
    LashwanaBusy.thinking => _t('Thinking…', 'ആലോചിക്കുന്നു…'),
    LashwanaBusy.calculating => _t('Calculating…', 'കണക്കാക്കുന്നു…'),
    LashwanaBusy.reading => _t(
      'Reading it on this phone…',
      'ഈ ഫോണിൽ വായിക്കുന്നു…',
    ),
    LashwanaBusy.identifying => _t(
      'Working out what it is…',
      'ഇത് എന്താണെന്ന് നോക്കുന്നു…',
    ),
  };

  // Ending the chat.
  String get endTitle => _t('End this chat?', 'ഈ ചാറ്റ് അവസാനിപ്പിക്കണോ?');
  String get endBody => _t(
    'The conversation and any document details read in it are kept only on '
        'this phone, and are deleted now. Saved quotes stay in My Quotes.',
    'ഈ സംഭാഷണവും അതിൽ വായിച്ച രേഖകളുടെ വിവരങ്ങളും ഈ ഫോണിൽ മാത്രമാണ് ഉള്ളത്, '
        'അവ ഇപ്പോൾ ഡിലീറ്റ് ആകും. സേവ് ചെയ്ത ക്വോട്ടുകൾ My Quotes-ൽ ഉണ്ടാകും.',
  );
  String get keep => _t('Keep', 'തുടരുക');
  String get endChat => _t('End chat', 'അവസാനിപ്പിക്കുക');

  // Minimised bar.
  String get restoreChat =>
      _t('Restore LashwanaAI chat', 'LashwanaAI ചാറ്റ് വീണ്ടും തുറക്കുക');
  String get tapToContinue => _t('tap to continue', 'തുടരാൻ ടാപ്പ് ചെയ്യുക');
  String get premiumReady => _t('Premium ready', 'പ്രീമിയം തയ്യാർ');
  String get workingOnIt => _t('Working on it…', 'ചെയ്തുകൊണ്ടിരിക്കുന്നു…');
  String get continueChatting =>
      _t('Tap to continue chatting', 'ചാറ്റ് തുടരാൻ ടാപ്പ് ചെയ്യുക');
  String quoteSaved(String number) =>
      _t('Quote $number saved', 'ക്വോട്ട് $number സേവ് ചെയ്തു');

  // No access, or no connection.
  String get unreachable => _t(
    'LashwanaAI could not be reached.',
    'LashwanaAI-യുമായി ബന്ധപ്പെടാനായില്ല.',
  );
  String get tryAgain => _t('Try again', 'വീണ്ടും ശ്രമിക്കുക');
  String get seePlans => _t('See plans', 'പ്ലാനുകൾ കാണുക');
  String get allowanceUsedUp =>
      _t("This month's allowance is used up", 'ഈ മാസത്തെ ഉപയോഗപരിധി കഴിഞ്ഞു');
  String get premiumFeature => _t(
    'LashwanaAI is a premium feature',
    'LashwanaAI ഒരു പ്രീമിയം ഫീച്ചറാണ്',
  );
  String get premiumFeatureBody => _t(
    'Read policies and RCs, price Private Car quotes by chat, and get '
        'answers from the knowledge hub.',
    'പോളിസികളും RC-യും വായിക്കാം, ചാറ്റിലൂടെ Private Car പ്രീമിയം കണക്കാക്കാം, '
        'നോളജ് ഹബ്ബിൽ നിന്ന് ഉത്തരങ്ങൾ നേടാം.',
  );

  // Opening screen and composer.
  String get scanWithCamera =>
      _t('Scan with camera', 'ക്യാമറയിൽ സ്കാൻ ചെയ്യുക');
  String get scanHint =>
      _t('Policy, RC or notice', 'പോളിസി, RC അല്ലെങ്കിൽ അറിയിപ്പ്');
  String get uploadFile => _t('Upload a file', 'ഫയൽ അപ്‌ലോഡ് ചെയ്യുക');
  String get uploadHint =>
      _t('PDF, photo or screenshot', 'PDF, ഫോട്ടോ അല്ലെങ്കിൽ സ്ക്രീൻഷോട്ട്');
  String get tryAsking => _t('TRY ASKING', 'ഇങ്ങനെ ചോദിച്ചുനോക്കൂ');
  String get camera => _t('Camera', 'ക്യാമറ');
  String get files => _t('Files', 'ഫയലുകൾ');
  String get attachDocument => _t('Attach document', 'രേഖ ചേർക്കുക');
  String get askAnything => _t('Ask LashwanaAI anything…', 'എന്തും ചോദിക്കൂ…');
  String get send => _t('Send', 'അയയ്ക്കുക');
  String get dismiss => _t('Dismiss', 'ഒഴിവാക്കുക');

  // An attached document.
  String get uploading => _t('Uploading…', 'അപ്‌ലോഡ് ചെയ്യുന്നു…');
  String get document => _t('Document', 'രേഖ');
  String pages(int n) => _t('$n page${n == 1 ? '' : 's'}', '$n പേജ്');
  String get readOnPhone => _t('read on this phone', 'ഈ ഫോണിൽ വായിച്ചു');
  String get detailsRemoved =>
      _t('personal details removed', 'വ്യക്തിഗത വിവരങ്ങൾ നീക്കി');
  String inRegister(String client, String status) => _t(
    'In your renewal register ($client, $status)',
    'നിങ്ങളുടെ പുതുക്കൽ രജിസ്റ്ററിലുണ്ട് ($client, $status)',
  );

  // A locked PDF.
  String pdfPasswordAsk({required bool wrong}) =>
      wrong
          ? _t(
            'That password did not open the PDF. Try again.',
            'ആ പാസ്‌വേഡ് ഉപയോഗിച്ച് PDF തുറക്കാനായില്ല. വീണ്ടും ശ്രമിക്കുക.',
          )
          : _t(
            'This PDF is password-protected. Enter its password to read it.',
            'ഈ PDF-ന് പാസ്‌വേഡ് ഉണ്ട്. വായിക്കാൻ പാസ്‌വേഡ് നൽകുക.',
          );
  String get pdfPassword => _t('PDF password', 'PDF പാസ്‌വേഡ്');
  String get cancel => _t('Cancel', 'റദ്ദാക്കുക');
  String get open => _t('Open', 'തുറക്കുക');

  // Premium and saved-quote cards.
  String productPremium(String product) =>
      _t('$product premium', '$product പ്രീമിയം');
  String get netPremium => _t('Net premium', 'നെറ്റ് പ്രീമിയം');
  String get totalPremium => _t('Total premium', 'ആകെ പ്രീമിയം');
  String get saveAsQuote => _t('Save as quote', 'ക്വോട്ട് സേവ് ചെയ്യുക');

  /// Sent as the agent's message.
  String get saveAsQuoteMessage =>
      _t('Save this as a quote', 'ഇത് ക്വോട്ടായി സേവ് ചെയ്യുക');
  String get openQuote =>
      _t('Open quote & share PDF', 'ക്വോട്ട് തുറന്ന് PDF പങ്കിടുക');

  // The quote form.
  String get chatInstead =>
      _t("I'd rather chat about this", 'ഇത് ചാറ്റിലൂടെ മതി');

  /// Sent as the agent's message.
  String chatInsteadMessage(String product) => _t(
    "I'd rather chat about this. Ask me the $product questions one at a time.",
    'ഇത് ചാറ്റിലൂടെ മതി. $product ചോദ്യങ്ങൾ ഓരോന്നായി എന്നോട് ചോദിക്കൂ.',
  );
  String get sent => _t('Sent', 'അയച്ചു');
  String get answeringInChat =>
      _t('Answering in chat instead', 'ചാറ്റിലൂടെ മറുപടി നൽകുന്നു');
  String get closed => _t('Closed', 'അടച്ചു');
  String get openForm => _t('Open form', 'ഫോം തുറക്കുക');
  String get closeForm => _t('Close form', 'ഫോം അടയ്ക്കുക');
  String get chooseDate => _t('Choose a date', 'തീയതി തിരഞ്ഞെടുക്കുക');
  String removeRow(String item, int n) =>
      _t('Remove ${item.toLowerCase()} $n', '$item $n നീക്കുക');
  String atLeast(int n, String item) =>
      _t('at least $n ${item.toLowerCase()}', 'കുറഞ്ഞത് $n $item');

  /// The first four of [missing], and how many more there are.
  String stillNeeded(List<String> missing) {
    final shown = missing.take(4).join(', ');
    final more = missing.length - 4;
    return more > 0
        ? _t(
          'Still needed: $shown and $more more',
          'ഇനി വേണ്ടത്: $shown, കൂടാതെ $more എണ്ണം കൂടി',
        )
        : _t('Still needed: $shown', 'ഇനി വേണ്ടത്: $shown');
  }

  // "How to use".
  String get helpIntro => _t(
    'Type a question, tap one of the examples below, or attach a document.',
    'ചോദ്യം ടൈപ്പ് ചെയ്യുക, താഴെയുള്ള ഉദാഹരണങ്ങളിൽ ഒന്ന് ടാപ്പ് ചെയ്യുക, '
        'അല്ലെങ്കിൽ ഒരു രേഖ ചേർക്കുക. മലയാളത്തിലോ ഇംഗ്ലീഷിലോ മംഗ്ലീഷിലോ ചോദിക്കാം.',
  );
  LashwanaHelpText get helpDocument =>
      _ml
          ? (
            title: 'രേഖ വായിക്കാൻ',
            body:
                '+ ബട്ടൺ ടാപ്പ് ചെയ്ത് ക്യാമറയിൽ സ്കാൻ ചെയ്യുക, അല്ലെങ്കിൽ PDF, ഫോട്ടോ, '
                'സ്ക്രീൻഷോട്ട് അപ്‌ലോഡ് ചെയ്യുക: പഴയ പോളിസി, RC, പുതുക്കൽ അറിയിപ്പ്, '
                'മറ്റൊരു കമ്പനിയുടെ ക്വോട്ട്. അത് എന്താണെന്നും അടുത്തതായി എന്ത് '
                'ചെയ്യണമെന്നും LashwanaAI പറഞ്ഞുതരും.',
            examples: const [
              'ഈ പോളിസിയുടെ കാലാവധി എന്ന് തീരും?',
              'ഈ പോളിസി പുതുക്കുക',
              'ഈ പോളിസിയിൽ എന്തൊക്കെ കവർ ചെയ്യും?',
            ],
          )
          : (
            title: 'Read a document',
            body:
                'Tap the + button, then scan with the camera or upload a PDF, '
                'photo or screenshot: an old policy, an RC, a renewal notice '
                "or another insurer's quote. LashwanaAI says what it is and "
                'what to do next.',
            examples: const [
              'When does this policy expire?',
              'Renew this policy',
              'Explain what this policy covers',
            ],
          );
  LashwanaHelpText get helpPremium =>
      _ml
          ? (
            title: 'പ്രീമിയം കണക്കാക്കാൻ',
            body:
                'ഏത് പ്രോഡക്റ്റിനെക്കുറിച്ചും ചോദിക്കാം. ആപ്പിലെ അതേ കാൽക്കുലേറ്റർ '
                'LashwanaAI തുറക്കും, നിങ്ങൾ പറഞ്ഞ വിവരങ്ങൾ പൂരിപ്പിക്കും, '
                'ഫലം ക്വോട്ടായി സേവ് ചെയ്യാനും കഴിയും.',
            examples: const [
              'പ്രീമിയം കണക്കാക്കുക',
              'Private Car പ്രീമിയം, 1200 cc പെട്രോൾ, IDV 6 ലക്ഷം',
              '150 cc ബൈക്കിന്റെ പ്രീമിയം',
              'നാലംഗ കുടുംബത്തിന് ഹെൽത്ത് ഇൻഷുറൻസ്',
            ],
          )
          : (
            title: 'Calculate a premium',
            body:
                'Ask for any product. LashwanaAI opens the same calculator as '
                'the app, fills in what you already said, and can save the '
                'result as a quote.',
            examples: const [
              'Calculate premium',
              'Private car premium, 1200 cc petrol, IDV 6 lakh',
              'Two wheeler premium for a 150 cc bike',
              'Health insurance for a family of four',
            ],
          );
  LashwanaHelpText get helpQuestions =>
      _ml
          ? (
            title: 'ഇൻഷുറൻസിനെക്കുറിച്ച് ചോദിക്കാൻ',
            body:
                'കവറുകൾ, ആഡ്-ഓണുകൾ, ക്ലെയിമുകൾ, നിയമങ്ങൾ എന്നിവയ്ക്ക് InsureFlowAI '
                'നോളജ് ഹബ്ബിൽ നിന്ന് ഉത്തരം നൽകും.',
            examples: const [
              'Zero Dep-ൽ എന്തൊക്കെ കവർ ചെയ്യും?',
              'ഇൻഷുറൻസ് കമ്പനി മാറുമ്പോൾ NCB എന്താകും?',
              'OD-യും TP-യും തമ്മിലുള്ള വ്യത്യാസം എന്താണ്?',
            ],
          )
          : (
            title: 'Ask about insurance',
            body:
                'Covers, add-ons, claims and rules, answered from the '
                'InsureFlowAI knowledge hub.',
            examples: const [
              'What does Zero Dep cover?',
              'How does NCB work when I change insurer?',
              'What is the difference between OD and TP?',
            ],
          );
  String get helpPrivacy => _t(
    "Your client's privacy: documents are read on this phone. Names, "
        'addresses, phone numbers, emails, PAN and Aadhaar are taken out '
        'before anything is sent. The chat is not stored; closing it deletes '
        'it.',
    'നിങ്ങളുടെ ഉപഭോക്താവിന്റെ സ്വകാര്യത: രേഖകൾ ഈ ഫോണിലാണ് വായിക്കുന്നത്. പേര്, '
        'വിലാസം, ഫോൺ നമ്പർ, ഇമെയിൽ, PAN, ആധാർ എന്നിവ നീക്കിയ ശേഷമേ എന്തെങ്കിലും '
        'അയയ്ക്കൂ. ചാറ്റ് എവിടെയും സൂക്ഷിക്കില്ല; അടയ്ക്കുമ്പോൾ ഡിലീറ്റ് ആകും.',
  );

  /// Messages made on the phone (reading a file, no connection) are written
  /// in English where they arise. One with no entry is shown as it is; the
  /// server's own messages already come in the chosen language.
  String error(String message) =>
      _ml ? (_errorsMalayalam[message] ?? message) : message;

  static const _errorsMalayalam = {
    'Not enough text could be read from this document. Try a clearer photo or '
            'the PDF.':
        'ഈ രേഖയിൽ നിന്ന് വേണ്ടത്ര വിവരങ്ങൾ വായിക്കാനായില്ല. കൂടുതൽ വ്യക്തമായ '
        'ഫോട്ടോയോ PDF-ഓ ഉപയോഗിക്കുക.',
    'The camera could not be opened. Check the camera permission.':
        'ക്യാമറ തുറക്കാനായില്ല. ക്യാമറയ്ക്കുള്ള അനുമതി പരിശോധിക്കുക.',
    'Files could not be opened on this device.':
        'ഈ ഫോണിൽ ഫയലുകൾ തുറക്കാനായില്ല.',
    'That file could not be opened.': 'ആ ഫയൽ തുറക്കാനായില്ല.',
    'That file could not be read.': 'ആ ഫയൽ വായിക്കാനായില്ല.',
    'That file is over 10 MB. Try a smaller PDF or photo.':
        'ആ ഫയൽ 10 MB-യിൽ കൂടുതലാണ്. ചെറിയ PDF അല്ലെങ്കിൽ ഫോട്ടോ ഉപയോഗിക്കുക.',
    'This PDF could not be opened. It may be damaged.':
        'ഈ PDF തുറക്കാനായില്ല. ഫയലിന് തകരാറുണ്ടാകാം.',
    'This file is not a PDF or an image that can be read.':
        'ഈ ഫയൽ വായിക്കാവുന്ന PDF-ഓ ചിത്രമോ അല്ല.',
    'Text recognition failed on this phone. Try a clearer photo.':
        'ഈ ഫോണിൽ എഴുത്ത് വായിക്കാനായില്ല. കൂടുതൽ വ്യക്തമായ ഫോട്ടോ ഉപയോഗിക്കുക.',
    'The server took too long to respond. Please try again.':
        'സെർവർ മറുപടി നൽകാൻ വൈകുന്നു. വീണ്ടും ശ്രമിക്കുക.',
    'Cannot reach the InsureFlowAI server. Check your connection and that the '
            'backend is running.':
        'InsureFlowAI സെർവറുമായി ബന്ധപ്പെടാനായില്ല. ഇന്റർനെറ്റ് കണക്ഷൻ പരിശോധിക്കുക.',
  };
}
