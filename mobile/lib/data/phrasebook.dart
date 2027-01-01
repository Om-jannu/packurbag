/// Offline phrasebook: bundled, static phrases. Nothing here is fetched.
///
/// The phrases are standard travel-phrasebook wording written by an AI model.
/// Native speakers have not checked them, which is why the screen tells the
/// reader to check with a local if it matters. Languages and phrases the
/// author was not confident about were left out rather than guessed.
library;

enum PhraseCategory {
  greetings('Greetings'),
  transport('Getting around'),
  food('Food and drink'),
  emergencies('Emergencies'),
  health('Health');

  const PhraseCategory(this.label);
  final String label;
}

/// One thing to say, in English. The wording per language is in
/// [phrasebookTexts], keyed by [id], so every language has the same set.
class PhraseDef {
  const PhraseDef(this.id, this.category, this.english);
  final String id;
  final PhraseCategory category;
  final String english;
}

/// The wording of one phrase in one language. [romanized] is a Latin-letter
/// reading for languages not written in Latin letters. [note] flags wording
/// that changes with the speaker or the region.
class PhraseText {
  const PhraseText(this.text, {this.romanized, this.note});
  final String text;
  final String? romanized;
  final String? note;
}

/// A phrase ready to show: English plus one language's wording.
class Phrase {
  const Phrase({
    required this.id,
    required this.category,
    required this.english,
    required this.text,
    this.romanized,
    this.note,
  });
  final String id;
  final PhraseCategory category;
  final String english;
  final String text;
  final String? romanized;
  final String? note;
}

class PhrasebookLanguage {
  const PhrasebookLanguage(this.code, this.name, {this.needsRomanization = false});

  /// The same code the translator uses, so voice lookup is shared.
  final String code;
  final String name;
  final bool needsRomanization;
}

/// Languages the phrasebook covers: a subset of the translator's list.
const phrasebookLanguages = <PhrasebookLanguage>[
  PhrasebookLanguage('fr', 'French'),
  PhrasebookLanguage('es', 'Spanish'),
  PhrasebookLanguage('de', 'German'),
  PhrasebookLanguage('it', 'Italian'),
  PhrasebookLanguage('pt', 'Portuguese'),
  PhrasebookLanguage('tr', 'Turkish'),
  PhrasebookLanguage('hi', 'Hindi', needsRomanization: true),
  PhrasebookLanguage('ja', 'Japanese', needsRomanization: true),
];

const phraseDefs = <PhraseDef>[
  PhraseDef('hello', PhraseCategory.greetings, 'Hello'),
  PhraseDef('how_are_you', PhraseCategory.greetings, 'How are you?'),
  PhraseDef('goodbye', PhraseCategory.greetings, 'Goodbye'),
  PhraseDef('please', PhraseCategory.greetings, 'Please'),
  PhraseDef('thank_you', PhraseCategory.greetings, 'Thank you'),
  PhraseDef('excuse_me', PhraseCategory.greetings, 'Excuse me'),
  PhraseDef('sorry', PhraseCategory.greetings, "I'm sorry"),
  PhraseDef('yes', PhraseCategory.greetings, 'Yes'),
  PhraseDef('no', PhraseCategory.greetings, 'No'),
  PhraseDef('dont_understand', PhraseCategory.greetings, "I don't understand"),
  PhraseDef('speak_english', PhraseCategory.greetings, 'Do you speak English?'),
  PhraseDef('toilet', PhraseCategory.transport, 'Where is the toilet?'),
  PhraseDef('station', PhraseCategory.transport, 'Where is the train station?'),
  PhraseDef('airport', PhraseCategory.transport, 'Where is the airport?'),
  PhraseDef('how_much', PhraseCategory.transport, 'How much is it?'),
  PhraseDef('taxi', PhraseCategory.transport, 'I need a taxi'),
  PhraseDef('stop_here', PhraseCategory.transport, 'Stop here, please'),
  PhraseDef('water', PhraseCategory.food, 'Water, please'),
  PhraseDef('bill', PhraseCategory.food, 'The bill, please'),
  PhraseDef('no_meat', PhraseCategory.food, 'No meat, please'),
  PhraseDef('not_spicy', PhraseCategory.food, 'Not too spicy, please'),
  PhraseDef('allergy_peanuts', PhraseCategory.food, 'I am allergic to peanuts'),
  PhraseDef('help', PhraseCategory.emergencies, 'Help!'),
  PhraseDef('need_help', PhraseCategory.emergencies, 'I need help'),
  PhraseDef('call_police', PhraseCategory.emergencies, 'Call the police'),
  PhraseDef('call_ambulance', PhraseCategory.emergencies, 'Call an ambulance'),
  PhraseDef('lost_passport', PhraseCategory.emergencies, 'I have lost my passport'),
  PhraseDef('need_doctor', PhraseCategory.health, 'I need a doctor'),
  PhraseDef('hospital', PhraseCategory.health, 'Where is the hospital?'),
  PhraseDef('pharmacy', PhraseCategory.health, 'Where is the pharmacy?'),
  PhraseDef('unwell', PhraseCategory.health, "I don't feel well"),
  PhraseDef('hurts_here', PhraseCategory.health, 'It hurts here'),
  PhraseDef('allergy_penicillin', PhraseCategory.health, 'I am allergic to penicillin'),
];

const phrasebookTexts = <String, Map<String, PhraseText>>{
  'fr': {
    'hello': PhraseText('Bonjour'),
    'how_are_you': PhraseText('Comment allez-vous ?'),
    'goodbye': PhraseText('Au revoir'),
    'please': PhraseText("S'il vous plaît"),
    'thank_you': PhraseText('Merci'),
    'excuse_me': PhraseText('Excusez-moi'),
    'sorry': PhraseText('Je suis désolé'),
    'yes': PhraseText('Oui'),
    'no': PhraseText('Non'),
    'dont_understand': PhraseText('Je ne comprends pas'),
    'speak_english': PhraseText('Parlez-vous anglais ?'),
    'toilet': PhraseText('Où sont les toilettes ?'),
    'station': PhraseText('Où est la gare ?'),
    'airport': PhraseText("Où est l'aéroport ?"),
    'how_much': PhraseText('Combien ça coûte ?'),
    'taxi': PhraseText("J'ai besoin d'un taxi"),
    'stop_here': PhraseText("Arrêtez-vous ici, s'il vous plaît"),
    'water': PhraseText("De l'eau, s'il vous plaît"),
    'bill': PhraseText("L'addition, s'il vous plaît"),
    'no_meat': PhraseText("Sans viande, s'il vous plaît"),
    'not_spicy': PhraseText("Pas trop épicé, s'il vous plaît"),
    'allergy_peanuts': PhraseText('Je suis allergique aux cacahuètes'),
    'help': PhraseText('Au secours !'),
    'need_help': PhraseText("J'ai besoin d'aide"),
    'call_police': PhraseText('Appelez la police'),
    'call_ambulance': PhraseText('Appelez une ambulance'),
    'lost_passport': PhraseText("J'ai perdu mon passeport"),
    'need_doctor': PhraseText("J'ai besoin d'un médecin"),
    'hospital': PhraseText("Où est l'hôpital ?"),
    'pharmacy': PhraseText('Où est la pharmacie ?'),
    'unwell': PhraseText('Je ne me sens pas bien'),
    'hurts_here': PhraseText("J'ai mal ici"),
    'allergy_penicillin': PhraseText('Je suis allergique à la pénicilline'),
  },
  'es': {
    'hello': PhraseText('Hola'),
    'how_are_you': PhraseText('¿Cómo está?'),
    'goodbye': PhraseText('Adiós'),
    'please': PhraseText('Por favor'),
    'thank_you': PhraseText('Gracias'),
    'excuse_me': PhraseText('Disculpe'),
    'sorry': PhraseText('Lo siento'),
    'yes': PhraseText('Sí'),
    'no': PhraseText('No'),
    'dont_understand': PhraseText('No entiendo'),
    'speak_english': PhraseText('¿Habla inglés?'),
    'toilet': PhraseText('¿Dónde está el baño?'),
    'station': PhraseText('¿Dónde está la estación de tren?'),
    'airport': PhraseText('¿Dónde está el aeropuerto?'),
    'how_much': PhraseText('¿Cuánto cuesta?'),
    'taxi': PhraseText('Necesito un taxi'),
    'stop_here': PhraseText('Pare aquí, por favor'),
    'water': PhraseText('Agua, por favor'),
    'bill': PhraseText('La cuenta, por favor'),
    'no_meat': PhraseText('Sin carne, por favor'),
    'not_spicy': PhraseText('No muy picante, por favor'),
    'allergy_peanuts': PhraseText(
      'Tengo alergia a los cacahuetes',
      note: 'In Latin America, peanuts are often called maní.',
    ),
    'help': PhraseText('¡Socorro!'),
    'need_help': PhraseText('Necesito ayuda'),
    'call_police': PhraseText('Llame a la policía'),
    'call_ambulance': PhraseText('Llame a una ambulancia'),
    'lost_passport': PhraseText('He perdido mi pasaporte'),
    'need_doctor': PhraseText('Necesito un médico'),
    'hospital': PhraseText('¿Dónde está el hospital?'),
    'pharmacy': PhraseText('¿Dónde está la farmacia?'),
    'unwell': PhraseText('No me siento bien'),
    'hurts_here': PhraseText('Me duele aquí'),
    'allergy_penicillin': PhraseText('Tengo alergia a la penicilina'),
  },
  'de': {
    'hello': PhraseText('Hallo'),
    'how_are_you': PhraseText('Wie geht es Ihnen?'),
    'goodbye': PhraseText('Auf Wiedersehen'),
    'please': PhraseText('Bitte'),
    'thank_you': PhraseText('Danke'),
    'excuse_me': PhraseText('Entschuldigung'),
    'sorry': PhraseText('Es tut mir leid'),
    'yes': PhraseText('Ja'),
    'no': PhraseText('Nein'),
    'dont_understand': PhraseText('Ich verstehe nicht'),
    'speak_english': PhraseText('Sprechen Sie Englisch?'),
    'toilet': PhraseText('Wo ist die Toilette?'),
    'station': PhraseText('Wo ist der Bahnhof?'),
    'airport': PhraseText('Wo ist der Flughafen?'),
    'how_much': PhraseText('Wie viel kostet das?'),
    'taxi': PhraseText('Ich brauche ein Taxi'),
    'stop_here': PhraseText('Halten Sie hier bitte an'),
    'water': PhraseText('Wasser, bitte'),
    'bill': PhraseText('Die Rechnung, bitte'),
    'no_meat': PhraseText('Ohne Fleisch, bitte'),
    'not_spicy': PhraseText('Nicht zu scharf, bitte'),
    'allergy_peanuts': PhraseText('Ich bin allergisch gegen Erdnüsse'),
    'help': PhraseText('Hilfe!'),
    'need_help': PhraseText('Ich brauche Hilfe'),
    'call_police': PhraseText('Rufen Sie die Polizei'),
    'call_ambulance': PhraseText('Rufen Sie einen Krankenwagen'),
    'lost_passport': PhraseText('Ich habe meinen Reisepass verloren'),
    'need_doctor': PhraseText('Ich brauche einen Arzt'),
    'hospital': PhraseText('Wo ist das Krankenhaus?'),
    'pharmacy': PhraseText('Wo ist die Apotheke?'),
    'unwell': PhraseText('Mir geht es nicht gut'),
    'hurts_here': PhraseText('Hier tut es weh'),
    'allergy_penicillin': PhraseText('Ich bin allergisch gegen Penicillin'),
  },
  'it': {
    'hello': PhraseText('Ciao'),
    'how_are_you': PhraseText('Come sta?'),
    'goodbye': PhraseText('Arrivederci'),
    'please': PhraseText('Per favore'),
    'thank_you': PhraseText('Grazie'),
    'excuse_me': PhraseText('Mi scusi'),
    'sorry': PhraseText('Mi dispiace'),
    'yes': PhraseText('Sì'),
    'no': PhraseText('No'),
    'dont_understand': PhraseText('Non capisco'),
    'speak_english': PhraseText('Parla inglese?'),
    'toilet': PhraseText("Dov'è il bagno?"),
    'station': PhraseText("Dov'è la stazione?"),
    'airport': PhraseText("Dov'è l'aeroporto?"),
    'how_much': PhraseText('Quanto costa?'),
    'taxi': PhraseText('Ho bisogno di un taxi'),
    'stop_here': PhraseText('Si fermi qui, per favore'),
    'water': PhraseText('Acqua, per favore'),
    'bill': PhraseText('Il conto, per favore'),
    'no_meat': PhraseText('Senza carne, per favore'),
    'not_spicy': PhraseText('Non troppo piccante, per favore'),
    'allergy_peanuts': PhraseText("Ho un'allergia alle arachidi"),
    'help': PhraseText('Aiuto!'),
    'need_help': PhraseText('Ho bisogno di aiuto'),
    'call_police': PhraseText('Chiami la polizia'),
    'call_ambulance': PhraseText("Chiami un'ambulanza"),
    'lost_passport': PhraseText('Ho perso il passaporto'),
    'need_doctor': PhraseText('Ho bisogno di un medico'),
    'hospital': PhraseText("Dov'è l'ospedale?"),
    'pharmacy': PhraseText("Dov'è la farmacia?"),
    'unwell': PhraseText('Non mi sento bene'),
    'hurts_here': PhraseText('Mi fa male qui'),
    'allergy_penicillin': PhraseText("Ho un'allergia alla penicillina"),
  },
  'pt': {
    'hello': PhraseText('Olá'),
    'how_are_you': PhraseText('Como está?'),
    'goodbye': PhraseText('Tchau'),
    'please': PhraseText('Por favor'),
    'thank_you': PhraseText('Obrigado', note: 'Women say "Obrigada".'),
    'excuse_me': PhraseText('Com licença'),
    'sorry': PhraseText('Desculpe'),
    'yes': PhraseText('Sim'),
    'no': PhraseText('Não'),
    'dont_understand': PhraseText('Não entendo'),
    'speak_english': PhraseText('Fala inglês?'),
    'toilet': PhraseText(
      'Onde fica o banheiro?',
      note: 'Brazilian wording. In Portugal, say "casa de banho".',
    ),
    'station': PhraseText('Onde fica a estação de trem?', note: 'In Portugal, say "comboio" instead of "trem".'),
    'airport': PhraseText('Onde fica o aeroporto?'),
    'how_much': PhraseText('Quanto custa?'),
    'taxi': PhraseText('Preciso de um táxi'),
    'stop_here': PhraseText('Pare aqui, por favor'),
    'water': PhraseText('Água, por favor'),
    'bill': PhraseText('A conta, por favor'),
    'no_meat': PhraseText('Sem carne, por favor'),
    'not_spicy': PhraseText('Não muito picante, por favor'),
    'allergy_peanuts': PhraseText('Tenho alergia a amendoim'),
    'help': PhraseText('Socorro!'),
    'need_help': PhraseText('Preciso de ajuda'),
    'call_police': PhraseText('Chame a polícia'),
    'call_ambulance': PhraseText('Chame uma ambulância'),
    'lost_passport': PhraseText('Perdi o meu passaporte'),
    'need_doctor': PhraseText('Preciso de um médico'),
    'hospital': PhraseText('Onde fica o hospital?'),
    'pharmacy': PhraseText('Onde fica a farmácia?'),
    'unwell': PhraseText('Não me sinto bem'),
    'hurts_here': PhraseText('Dói aqui'),
    'allergy_penicillin': PhraseText('Tenho alergia a penicilina'),
  },
  'tr': {
    'hello': PhraseText('Merhaba'),
    'how_are_you': PhraseText('Nasılsınız?'),
    'goodbye': PhraseText('Hoşça kalın'),
    'please': PhraseText('Lütfen'),
    'thank_you': PhraseText('Teşekkür ederim'),
    'excuse_me': PhraseText('Affedersiniz'),
    'sorry': PhraseText('Özür dilerim'),
    'yes': PhraseText('Evet'),
    'no': PhraseText('Hayır'),
    'dont_understand': PhraseText('Anlamıyorum'),
    'speak_english': PhraseText('İngilizce biliyor musunuz?'),
    'toilet': PhraseText('Tuvalet nerede?'),
    'station': PhraseText('Tren istasyonu nerede?'),
    'airport': PhraseText('Havalimanı nerede?'),
    'how_much': PhraseText('Bu ne kadar?'),
    'taxi': PhraseText('Taksiye ihtiyacım var'),
    'stop_here': PhraseText('Burada durun, lütfen'),
    'water': PhraseText('Su, lütfen'),
    'bill': PhraseText('Hesap, lütfen'),
    'no_meat': PhraseText('Et istemiyorum, lütfen'),
    'not_spicy': PhraseText('Çok acı olmasın, lütfen'),
    'allergy_peanuts': PhraseText('Yer fıstığına alerjim var'),
    'help': PhraseText('İmdat!'),
    'need_help': PhraseText('Yardıma ihtiyacım var'),
    'call_police': PhraseText('Polisi çağırın'),
    'call_ambulance': PhraseText('Ambulans çağırın'),
    'lost_passport': PhraseText('Pasaportumu kaybettim'),
    'need_doctor': PhraseText('Doktora ihtiyacım var'),
    'hospital': PhraseText('Hastane nerede?'),
    'pharmacy': PhraseText('Eczane nerede?'),
    'unwell': PhraseText('Kendimi iyi hissetmiyorum'),
    'hurts_here': PhraseText('Burası ağrıyor'),
    'allergy_penicillin': PhraseText('Penisiline alerjim var'),
  },
  'hi': {
    'hello': PhraseText('नमस्ते', romanized: 'Namaste'),
    'how_are_you': PhraseText('आप कैसे हैं?', romanized: 'Aap kaise hain?'),
    'goodbye': PhraseText('अलविदा', romanized: 'Alvida'),
    'please': PhraseText('कृपया', romanized: 'Kripya'),
    'thank_you': PhraseText('धन्यवाद', romanized: 'Dhanyavaad'),
    'excuse_me': PhraseText('माफ़ कीजिए', romanized: 'Maaf kijiye'),
    'sorry': PhraseText('मुझे खेद है', romanized: 'Mujhe khed hai'),
    'yes': PhraseText('हाँ', romanized: 'Haan'),
    'no': PhraseText('नहीं', romanized: 'Nahin'),
    'dont_understand': PhraseText('मुझे समझ नहीं आया', romanized: 'Mujhe samajh nahin aaya'),
    'speak_english': PhraseText('क्या आप अंग्रेज़ी बोलते हैं?', romanized: 'Kya aap angrezi bolte hain?'),
    'toilet': PhraseText('शौचालय कहाँ है?', romanized: 'Shauchalay kahaan hai?'),
    'station': PhraseText('रेलवे स्टेशन कहाँ है?', romanized: 'Railway station kahaan hai?'),
    'airport': PhraseText('एयरपोर्ट कहाँ है?', romanized: 'Airport kahaan hai?'),
    'how_much': PhraseText('यह कितने का है?', romanized: 'Yeh kitne ka hai?'),
    'taxi': PhraseText('मुझे टैक्सी चाहिए', romanized: 'Mujhe taxi chahiye'),
    'stop_here': PhraseText('यहाँ रुकिए, कृपया', romanized: 'Yahaan rukiye, kripya'),
    'water': PhraseText('पानी, कृपया', romanized: 'Paani, kripya'),
    'bill': PhraseText('बिल, कृपया', romanized: 'Bill, kripya'),
    'no_meat': PhraseText('बिना मांस के, कृपया', romanized: 'Bina maans ke, kripya'),
    'not_spicy': PhraseText('कम तीखा, कृपया', romanized: 'Kam teekha, kripya'),
    'allergy_peanuts': PhraseText('मुझे मूंगफली से एलर्जी है', romanized: 'Mujhe moongphali se allergy hai'),
    'help': PhraseText('बचाओ!', romanized: 'Bachao!'),
    'need_help': PhraseText('मुझे मदद चाहिए', romanized: 'Mujhe madad chahiye'),
    'call_police': PhraseText('पुलिस को बुलाइए', romanized: 'Police ko bulaiye'),
    'call_ambulance': PhraseText('एम्बुलेंस बुलाइए', romanized: 'Ambulance bulaiye'),
    'lost_passport': PhraseText('मेरा पासपोर्ट खो गया है', romanized: 'Mera passport kho gaya hai'),
    'need_doctor': PhraseText('मुझे डॉक्टर चाहिए', romanized: 'Mujhe doctor chahiye'),
    'hospital': PhraseText('अस्पताल कहाँ है?', romanized: 'Aspatal kahaan hai?'),
    'pharmacy': PhraseText('दवाई की दुकान कहाँ है?', romanized: 'Dawaai ki dukaan kahaan hai?'),
    'unwell': PhraseText('मेरी तबीयत ठीक नहीं है', romanized: 'Meri tabiyat theek nahin hai'),
    'hurts_here': PhraseText('यहाँ दर्द है', romanized: 'Yahaan dard hai'),
    'allergy_penicillin': PhraseText('मुझे पेनिसिलिन से एलर्जी है', romanized: 'Mujhe penicillin se allergy hai'),
  },
  'ja': {
    'hello': PhraseText('こんにちは', romanized: 'Konnichiwa'),
    'how_are_you': PhraseText('お元気ですか？', romanized: 'O-genki desu ka?'),
    'goodbye': PhraseText('さようなら', romanized: 'Sayounara'),
    'please': PhraseText('お願いします', romanized: 'Onegai shimasu'),
    'thank_you': PhraseText('ありがとうございます', romanized: 'Arigatou gozaimasu'),
    'excuse_me': PhraseText('すみません', romanized: 'Sumimasen'),
    'sorry': PhraseText('ごめんなさい', romanized: 'Gomen nasai'),
    'yes': PhraseText('はい', romanized: 'Hai'),
    'no': PhraseText('いいえ', romanized: 'Iie'),
    'dont_understand': PhraseText('わかりません', romanized: 'Wakarimasen'),
    'speak_english': PhraseText('英語は話せますか？', romanized: 'Eigo wa hanasemasu ka?'),
    'toilet': PhraseText('トイレはどこですか？', romanized: 'Toire wa doko desu ka?'),
    'station': PhraseText('駅はどこですか？', romanized: 'Eki wa doko desu ka?'),
    'airport': PhraseText('空港はどこですか？', romanized: 'Kuukou wa doko desu ka?'),
    'how_much': PhraseText('いくらですか？', romanized: 'Ikura desu ka?'),
    'taxi': PhraseText('タクシーをお願いします', romanized: 'Takushii o onegai shimasu'),
    'stop_here': PhraseText('ここで止めてください', romanized: 'Koko de tomete kudasai'),
    'water': PhraseText('お水をください', romanized: 'O-mizu o kudasai'),
    'bill': PhraseText('お会計をお願いします', romanized: 'O-kaikei o onegai shimasu'),
    'no_meat': PhraseText('肉なしでお願いします', romanized: 'Niku nashi de onegai shimasu'),
    'not_spicy': PhraseText('辛くしないでください', romanized: 'Karaku shinaide kudasai'),
    'allergy_peanuts': PhraseText('ピーナッツアレルギーがあります', romanized: 'Piinattsu arerugii ga arimasu'),
    'help': PhraseText('助けて！', romanized: 'Tasukete!'),
    'need_help': PhraseText('助けが必要です', romanized: 'Tasuke ga hitsuyou desu'),
    'call_police': PhraseText('警察を呼んでください', romanized: 'Keisatsu o yonde kudasai'),
    'call_ambulance': PhraseText('救急車を呼んでください', romanized: 'Kyuukyuusha o yonde kudasai'),
    'lost_passport': PhraseText('パスポートをなくしました', romanized: 'Pasupooto o nakushimashita'),
    'need_doctor': PhraseText('医者が必要です', romanized: 'Isha ga hitsuyou desu'),
    'hospital': PhraseText('病院はどこですか？', romanized: 'Byouin wa doko desu ka?'),
    'pharmacy': PhraseText('薬局はどこですか？', romanized: 'Yakkyoku wa doko desu ka?'),
    'unwell': PhraseText('具合が悪いです', romanized: 'Guai ga warui desu'),
    'hurts_here': PhraseText('ここが痛いです', romanized: 'Koko ga itai desu'),
    'allergy_penicillin': PhraseText('ペニシリンアレルギーがあります', romanized: 'Penishirin arerugii ga arimasu'),
  },
};

/// Every phrase of [languageCode], in display order. Empty for a language
/// the phrasebook does not have.
List<Phrase> phrasesFor(String languageCode) {
  final texts = phrasebookTexts[languageCode];
  if (texts == null) return const [];
  return [
    for (final def in phraseDefs)
      if (texts[def.id] case final t?)
        Phrase(
          id: def.id,
          category: def.category,
          english: def.english,
          text: t.text,
          romanized: t.romanized,
          note: t.note,
        ),
  ];
}

const phrasebookFooter = 'Check with a local if it matters.';
