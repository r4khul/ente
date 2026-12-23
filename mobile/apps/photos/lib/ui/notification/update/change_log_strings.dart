import "dart:ui";

class ChangeLogStrings {
  const ChangeLogStrings({
    required this.tapToContinue,
    required this.takeALook,
    required this.giftStorage,
    required this.signUp,
    required this.more,
    required this.summary,
    required this.photobook,
    required this.albumName,
    required this.memories,
    required this.memoryVideos,
    required this.backup,
    required this.placeMap,
    required this.details,
    required this.captureDates,
    required this.postQuantum,
    required this.battery,
  });

  final String tapToContinue;
  final String takeALook;
  final String giftStorage;
  final String signUp;
  final String more;
  final String summary;
  final (String, String) photobook;
  final String albumName;
  final (String, String) memories;
  final (String, String) memoryVideos;
  final (String, String) backup;
  final (String, String) placeMap;
  final (String, String) details;
  final (String, String) captureDates;
  final (String, String) postQuantum;
  final (String, String) battery;

  static ChangeLogStrings of(Locale locale) {
    final country = locale.countryCode;
    final key = country != null && country.isNotEmpty
        ? "${locale.languageCode}_$country"
        : locale.languageCode;
    return _translations[key] ??
        _translations[locale.languageCode] ??
        _translations["en"]!;
  }
}

const _translations = {
  "en": ChangeLogStrings(
    giftStorage: "Gift free storage",
    signUp: "Sign up for Ente",
    tapToContinue: "Tap to continue",
    takeALook: "Take a look",
    more: "Also in this update",
    summary:
        "Make photobooks, watch full-screen memories, share them as videos, and more.",
    photobook: (
      "Make a photobook",
      "Turn an album into a printed book you can hold.",
    ),
    albumName: "Our year",
    memories: (
      "Full-screen memories",
      "Photos fill the screen and gently move.",
    ),
    memoryVideos: (
      "Memories as videos",
      "Turn a memory into a video to share.",
    ),
    backup: ("See backup progress", "Your home screen shows what's backed up."),
    placeMap: (
      "See a place on the map",
      "Open a place and tap the map button.",
    ),
    details: (
      "Swipe through photo details",
      "No need to close one to see the next.",
    ),
    captureDates: (
      "Right dates when you travel",
      "Photos stay on the day you took them.",
    ),
    postQuantum: (
      "Post-quantum encryption",
      "Gets sharing, sign-in and casting ready for quantum computers.",
    ),
    battery: ("Easier on your battery", "Ente uses less power when left open."),
  ),
  "ca": ChangeLogStrings(
    giftStorage: "Regala emmagatzematge gratuït",
    signUp: "Registra't a Ente",
    tapToContinue: "Toca per continuar",
    takeALook: "Fes-hi un cop d'ull",
    more: "També en aquesta actualització",
    summary:
        "Fes llibres de fotos, mira records a pantalla completa, comparteix-los com a vídeos i molt més.",
    photobook: (
      "Fes un llibre de fotos",
      "Converteix un àlbum en un llibre imprès que pots tenir a les mans.",
    ),
    albumName: "El nostre any",
    memories: (
      "Records a pantalla completa",
      "Les fotos omplen la pantalla i es mouen suaument mentre les mires.",
    ),
    memoryVideos: (
      "Comparteix records com a vídeos",
      "Converteix un record en un vídeo que pots enviar a qualsevol persona.",
    ),
    backup: (
      "Mira el progrés de la còpia",
      "La pantalla d'inici mostra quantes fotos ja tenen còpia.",
    ),
    placeMap: ("Mira un lloc al mapa", "Obre un lloc i toca el botó del mapa."),
    details: (
      "Llisca entre detalls de fotos",
      "Mira els detalls de la foto següent amb un sol gest.",
    ),
    captureDates: (
      "Dates correctes quan viatges",
      "Les fotos es queden al dia que les vas fer.",
    ),
    postQuantum: (
      "Xifratge postquàntic",
      "Prepara la compartició, l'inici de sessió i la transmissió per als ordinadors quàntics.",
    ),
    battery: (
      "Gasta menys bateria",
      "Ente consumeix menys quan no toques la pantalla.",
    ),
  ),
  "cs": ChangeLogStrings(
    giftStorage: "Darujte úložiště zdarma",
    signUp: "Zaregistrujte se do Ente",
    tapToContinue: "Klepnutím pokračujte",
    takeALook: "Podívejte se",
    more: "Také v této aktualizaci",
    summary:
        "Vytvářejte fotoknihy, sledujte vzpomínky na celou obrazovku, sdílejte je jako videa a mnoho dalšího.",
    photobook: (
      "Vytvořte si fotoknihu",
      "Proměňte album v tištěnou knihu, kterou si vezmete do ruky.",
    ),
    albumName: "Náš rok",
    memories: (
      "Vzpomínky na celou obrazovku",
      "Fotky vyplní obrazovku a při sledování se jemně pohybují.",
    ),
    memoryVideos: (
      "Sdílejte vzpomínky jako videa",
      "Proměňte vzpomínku ve video, které můžete komukoli poslat.",
    ),
    backup: (
      "Průběh zálohování",
      "Na domovské obrazovce vidíte, kolik fotek je zálohováno.",
    ),
    placeMap: (
      "Zobrazte si místo na mapě",
      "Otevřete místo a klepněte na tlačítko mapy.",
    ),
    details: (
      "Přejíždějte mezi detaily fotek",
      "Detaily další fotky zobrazíte jedním přejetím.",
    ),
    captureDates: (
      "Správná data i na cestách",
      "Fotky zůstanou u dne, kdy jste je vyfotili.",
    ),
    postQuantum: (
      "Postkvantové šifrování",
      "Připravuje sdílení, přihlašování a přenášení na kvantové počítače.",
    ),
    battery: (
      "Šetří baterii",
      "Ente spotřebuje méně energie, když se nedotýkáte obrazovky.",
    ),
  ),
  "de": ChangeLogStrings(
    giftStorage: "Gratis-Speicher verschenken",
    signUp: "Bei Ente registrieren",
    tapToContinue: "Zum Fortfahren antippen",
    takeALook: "Ansehen",
    more: "Außerdem in diesem Update",
    summary:
        "Erstelle Fotobücher, sieh dir Erinnerungen im Vollbild an, teile sie als Videos und mehr.",
    photobook: (
      "Erstelle ein Fotobuch",
      "Mach aus einem Album ein gedrucktes Buch zum Anfassen.",
    ),
    albumName: "Unser Jahr",
    memories: (
      "Erinnerungen im Vollbild",
      "Fotos füllen den Bildschirm und bewegen sich sanft beim Ansehen.",
    ),
    memoryVideos: (
      "Teile Erinnerungen als Videos",
      "Mach aus einer Erinnerung ein Video, das du allen schicken kannst.",
    ),
    backup: (
      "Fortschritt der Sicherung",
      "Der Startbildschirm zeigt, wie viele Fotos gesichert sind.",
    ),
    placeMap: (
      "Orte auf der Karte ansehen",
      "Öffne einen Ort und tippe auf das Kartensymbol.",
    ),
    details: (
      "Durch Fotodetails wischen",
      "Sieh dir die Details des nächsten Fotos mit einem Wisch an.",
    ),
    captureDates: (
      "Richtiges Datum auf Reisen",
      "Fotos bleiben an dem Tag, an dem du sie gemacht hast.",
    ),
    postQuantum: (
      "Post-Quanten-Verschlüsselung",
      "Macht Teilen, Anmelden und Übertragen bereit für Quantencomputer.",
    ),
    battery: (
      "Schont deinen Akku",
      "Ente braucht weniger Strom, wenn du nichts antippst.",
    ),
  ),
  "es": ChangeLogStrings(
    giftStorage: "Regala almacenamiento gratis",
    signUp: "Regístrate en Ente",
    tapToContinue: "Toca para continuar",
    takeALook: "Echa un vistazo",
    more: "También en esta actualización",
    summary:
        "Crea fotolibros, mira recuerdos a pantalla completa, compártelos como vídeos y mucho más.",
    photobook: (
      "Crea un fotolibro",
      "Convierte un álbum en un libro impreso que puedes tener en tus manos.",
    ),
    albumName: "Nuestro año",
    memories: (
      "Recuerdos a pantalla completa",
      "Las fotos llenan la pantalla y se mueven suavemente mientras las miras.",
    ),
    memoryVideos: (
      "Comparte recuerdos como vídeos",
      "Convierte un recuerdo en un vídeo que puedes enviar a cualquiera.",
    ),
    backup: (
      "Progreso de tu copia",
      "La pantalla de inicio muestra cuántas fotos tienen copia.",
    ),
    placeMap: (
      "Mira un lugar en el mapa",
      "Abre un lugar y toca el botón del mapa.",
    ),
    details: (
      "Desliza entre detalles de fotos",
      "Mira los detalles de la siguiente foto con un solo gesto.",
    ),
    captureDates: (
      "Fechas correctas al viajar",
      "Las fotos se quedan en el día en que las tomaste.",
    ),
    postQuantum: (
      "Cifrado poscuántico",
      "Prepara el uso compartido, el inicio de sesión y la transmisión para la computación cuántica.",
    ),
    battery: (
      "Gasta menos batería",
      "Ente consume menos cuando no tocas la pantalla.",
    ),
  ),
  "fr": ChangeLogStrings(
    giftStorage: "Offrez du stockage gratuit",
    signUp: "Inscrivez-vous à Ente",
    tapToContinue: "Appuyez pour continuer",
    takeALook: "Jetez un œil",
    more: "Aussi dans cette mise à jour",
    summary:
        "Créez des livres photo, regardez vos souvenirs en plein écran, partagez-les en vidéo, et plus encore.",
    photobook: (
      "Créez un livre photo",
      "Transformez un album en livre imprimé à tenir entre vos mains.",
    ),
    albumName: "Notre année",
    memories: (
      "Souvenirs en plein écran",
      "Les photos remplissent l’écran et bougent en douceur sous vos yeux.",
    ),
    memoryVideos: (
      "Partagez vos souvenirs en vidéo",
      "Transformez un souvenir en vidéo à envoyer à qui vous voulez.",
    ),
    backup: (
      "Suivez votre sauvegarde",
      "L’écran d’accueil indique combien de photos sont sauvegardées.",
    ),
    placeMap: (
      "Voyez un lieu sur la carte",
      "Ouvrez un lieu et touchez le bouton de la carte.",
    ),
    details: (
      "Balayez les détails des photos",
      "Voyez les détails de la photo suivante d’un seul geste.",
    ),
    captureDates: (
      "Les bonnes dates en voyage",
      "Les photos restent au jour où vous les avez prises.",
    ),
    postQuantum: (
      "Chiffrement post-quantique",
      "Prépare le partage, la connexion et la diffusion à l’arrivée des ordinateurs quantiques.",
    ),
    battery: (
      "Ménage votre batterie",
      "Ente consomme moins quand vous ne touchez pas l’écran.",
    ),
  ),
  "id": ChangeLogStrings(
    giftStorage: "Hadiahkan penyimpanan gratis",
    signUp: "Daftar ke Ente",
    tapToContinue: "Ketuk untuk melanjutkan",
    takeALook: "Coba lihat",
    more: "Juga di pembaruan ini",
    summary:
        "Buat buku foto, tonton kenangan layar penuh, bagikan sebagai video, dan lainnya.",
    photobook: (
      "Buat buku foto",
      "Ubah album menjadi buku cetak yang bisa kamu pegang.",
    ),
    albumName: "Tahun kita",
    memories: (
      "Kenangan layar penuh",
      "Foto memenuhi layar dan bergerak lembut saat kamu menonton.",
    ),
    memoryVideos: (
      "Bagikan kenangan sebagai video",
      "Ubah kenangan menjadi video yang bisa kamu kirim ke siapa saja.",
    ),
    backup: (
      "Lihat progres pencadangan",
      "Layar beranda menunjukkan berapa foto yang sudah dicadangkan.",
    ),
    placeMap: ("Lihat tempat di peta", "Buka tempat, lalu ketuk tombol peta."),
    details: (
      "Geser antar rincian foto",
      "Lihat rincian foto berikutnya dengan sekali geser.",
    ),
    captureDates: (
      "Tanggal tepat saat bepergian",
      "Foto tetap di hari saat kamu mengambilnya.",
    ),
    postQuantum: (
      "Enkripsi pascakuantum",
      "Menyiapkan fitur berbagi, masuk, dan transmisi untuk era komputer kuantum.",
    ),
    battery: (
      "Lebih hemat baterai",
      "Ente memakai lebih sedikit daya saat layar tidak disentuh.",
    ),
  ),
  "it": ChangeLogStrings(
    giftStorage: "Regala spazio gratuito",
    signUp: "Iscriviti a Ente",
    tapToContinue: "Tocca per continuare",
    takeALook: "Dai un’occhiata",
    more: "Anche in questo aggiornamento",
    summary:
        "Crea fotolibri, guarda i ricordi a schermo intero, condividili come video e altro ancora.",
    photobook: (
      "Crea un fotolibro",
      "Trasforma un album in un libro stampato da tenere tra le mani.",
    ),
    albumName: "Il nostro anno",
    memories: (
      "Ricordi a schermo intero",
      "Le foto riempiono lo schermo e si muovono dolcemente mentre le guardi.",
    ),
    memoryVideos: (
      "Condividi i ricordi come video",
      "Trasforma un ricordo in un video da inviare a chi vuoi.",
    ),
    backup: (
      "Segui il tuo backup",
      "La schermata principale mostra quante foto hanno un backup.",
    ),
    placeMap: (
      "Guarda un luogo sulla mappa",
      "Apri un luogo e tocca il pulsante della mappa.",
    ),
    details: (
      "Scorri i dettagli delle foto",
      "Guarda i dettagli della foto successiva con un gesto.",
    ),
    captureDates: (
      "Date giuste in viaggio",
      "Le foto restano nel giorno in cui le hai scattate.",
    ),
    postQuantum: (
      "Crittografia post-quantistica",
      "Prepara condivisione, accesso e trasmissione ai computer quantistici.",
    ),
    battery: (
      "Consuma meno batteria",
      "Ente usa meno energia quando non tocchi lo schermo.",
    ),
  ),
  "ja": ChangeLogStrings(
    giftStorage: "無料ストレージを贈る",
    signUp: "Enteに登録",
    tapToContinue: "タップして続行",
    takeALook: "見てみる",
    more: "今回のアップデートではほかにも",
    summary: "フォトブックを作ったり、思い出を全画面で見たり、動画にして共有したりできるようになりました。",
    photobook: ("フォトブックを作成", "アルバムを、手に取れる一冊の本にできます。"),
    albumName: "私たちの一年",
    memories: ("全画面の思い出", "写真が画面いっぱいに広がり、ゆっくりと動きます。"),
    memoryVideos: ("思い出を動画で共有", "思い出を動画にして、誰にでも送れます。"),
    backup: ("バックアップの進み具合", "バックアップ済みの写真の枚数をホーム画面で確認できます。"),
    placeMap: ("場所を地図で見る", "場所を開いて、地図ボタンをタップします。"),
    details: ("写真の詳細をスワイプ", "スワイプするだけで次の写真の詳細を見られます。"),
    captureDates: ("旅行先でも正しい日付", "写真は撮影した日のまま表示されます。"),
    postQuantum: ("耐量子暗号", "共有、ログイン、キャストを量子コンピューターの時代に備えます。"),
    battery: ("バッテリーにやさしく", "画面に触れていない間、Ente の電力消費を抑えます。"),
  ),
  "ko": ChangeLogStrings(
    giftStorage: "무료 저장 공간 선물하기",
    signUp: "Ente 가입하기",
    tapToContinue: "계속하려면 누르세요",
    takeALook: "살펴보기",
    more: "이번 업데이트의 다른 소식",
    summary: "포토북을 만들고, 추억을 전체 화면으로 보고, 동영상으로 공유하는 등 새로운 기능을 만나 보세요.",
    photobook: ("포토북 만들기", "앨범을 손에 쥘 수 있는 인쇄된 책으로 만들어 보세요."),
    albumName: "우리의 한 해",
    memories: ("전체 화면 추억", "사진이 화면을 가득 채우고 부드럽게 움직여요."),
    memoryVideos: ("추억을 동영상으로 공유", "추억을 누구에게나 보낼 수 있는 동영상으로 만들어 보세요."),
    backup: ("백업 진행 상황 보기", "사진이 몇 장 백업됐는지 홈 화면에서 확인하세요."),
    placeMap: ("장소를 지도에서 보기", "장소를 열고 지도 버튼을 탭하세요."),
    details: ("사진 세부 정보 넘겨 보기", "한 번 밀면 다음 사진의 세부 정보가 보여요."),
    captureDates: ("여행 중에도 정확한 날짜", "사진은 찍은 날짜에 그대로 있어요."),
    postQuantum: ("양자 내성 암호화", "양자 컴퓨터 시대에 맞춰 공유, 로그인, 캐스트를 준비해요."),
    battery: ("배터리를 더 적게 사용", "화면을 만지지 않을 때 Ente가 전력을 덜 써요."),
  ),
  "nl": ChangeLogStrings(
    giftStorage: "Geef gratis opslag cadeau",
    signUp: "Registreer bij Ente",
    tapToContinue: "Tik om door te gaan",
    takeALook: "Neem een kijkje",
    more: "Ook in deze update",
    summary:
        "Maak fotoboeken, bekijk herinneringen op volledig scherm, deel ze als video's en meer.",
    photobook: (
      "Maak een fotoboek",
      "Maak van een album een gedrukt boek dat je kunt vasthouden.",
    ),
    albumName: "Ons jaar",
    memories: (
      "Herinneringen op volledig scherm",
      "Foto's vullen het scherm en bewegen zachtjes terwijl je kijkt.",
    ),
    memoryVideos: (
      "Deel herinneringen als video's",
      "Maak van een herinnering een video die je naar iedereen kunt sturen.",
    ),
    backup: (
      "Voortgang van je back-up",
      "Op het startscherm zie je van hoeveel foto's een back-up is.",
    ),
    placeMap: (
      "Bekijk een plek op de kaart",
      "Open een plek en tik op de kaartknop.",
    ),
    details: (
      "Veeg door fotodetails",
      "Bekijk de details van de volgende foto met één veeg.",
    ),
    captureDates: (
      "Juiste datums op reis",
      "Foto's blijven op de dag dat je ze maakte.",
    ),
    postQuantum: (
      "Post-quantumencryptie",
      "Maakt delen, inloggen en casten klaar voor quantumcomputers.",
    ),
    battery: (
      "Zuiniger met je batterij",
      "Ente verbruikt minder als je het scherm niet aanraakt.",
    ),
  ),
  "no": ChangeLogStrings(
    giftStorage: "Gi bort gratis lagring",
    signUp: "Registrer deg hos Ente",
    tapToContinue: "Trykk for å fortsette",
    takeALook: "Ta en titt",
    more: "Også i denne oppdateringen",
    summary:
        "Lag fotobøker, se minner i fullskjerm, del dem som videoer og mer.",
    photobook: (
      "Lag en fotobok",
      "Gjør et album om til en trykt bok du kan holde i.",
    ),
    albumName: "Året vårt",
    memories: (
      "Minner i fullskjerm",
      "Bildene fyller skjermen og beveger seg rolig mens du ser på.",
    ),
    memoryVideos: (
      "Del minner som videoer",
      "Gjør et minne om til en video du kan sende til hvem som helst.",
    ),
    backup: (
      "Følg sikkerhetskopieringen",
      "Startskjermen viser hvor mange bilder som er sikkerhetskopiert.",
    ),
    placeMap: ("Se et sted på kartet", "Åpne et sted og trykk på kartknappen."),
    details: (
      "Sveip gjennom bildedetaljer",
      "Se detaljene for neste bilde med ett sveip.",
    ),
    captureDates: (
      "Riktige datoer på reise",
      "Bildene blir på dagen du tok dem.",
    ),
    postQuantum: (
      "Postkvantekryptering",
      "Gjør deling, innlogging og casting klare for kvantedatamaskiner.",
    ),
    battery: (
      "Sparer batteri",
      "Ente bruker mindre strøm når du ikke berører skjermen.",
    ),
  ),
  "pl": ChangeLogStrings(
    giftStorage: "Podaruj darmową przestrzeń",
    signUp: "Zarejestruj się w Ente",
    tapToContinue: "Naciśnij, aby kontynuować",
    takeALook: "Rzuć okiem",
    more: "Także w tej aktualizacji",
    summary:
        "Twórz fotoksiążki, oglądaj wspomnienia na pełnym ekranie, udostępniaj je jako filmy i nie tylko.",
    photobook: (
      "Stwórz fotoksiążkę",
      "Zamień album w drukowaną książkę, którą weźmiesz do ręki.",
    ),
    albumName: "Nasz rok",
    memories: (
      "Wspomnienia na pełnym ekranie",
      "Zdjęcia wypełniają ekran i delikatnie się poruszają.",
    ),
    memoryVideos: (
      "Udostępniaj wspomnienia jako filmy",
      "Zamień wspomnienie w film, który wyślesz każdemu.",
    ),
    backup: (
      "Postęp kopii zapasowej",
      "Ekran główny pokazuje, ile zdjęć ma już kopię.",
    ),
    placeMap: (
      "Zobacz miejsce na mapie",
      "Otwórz miejsce i stuknij przycisk mapy.",
    ),
    details: (
      "Przesuwaj szczegóły zdjęć",
      "Zobacz szczegóły kolejnego zdjęcia jednym przesunięciem.",
    ),
    captureDates: (
      "Właściwe daty w podróży",
      "Zdjęcia zostają przy dniu, w którym je zrobiono.",
    ),
    postQuantum: (
      "Szyfrowanie postkwantowe",
      "Przygotowuje udostępnianie, logowanie i przesyłanie na TV na erę komputerów kwantowych.",
    ),
    battery: (
      "Oszczędza baterię",
      "Ente zużywa mniej energii, gdy nie dotykasz ekranu.",
    ),
  ),
  "pt_BR": ChangeLogStrings(
    giftStorage: "Dê armazenamento grátis",
    signUp: "Cadastre-se no Ente",
    tapToContinue: "Toque para continuar",
    takeALook: "Dê uma olhada",
    more: "Também nesta atualização",
    summary:
        "Crie fotolivros, veja memórias em tela cheia, compartilhe como vídeos e muito mais.",
    photobook: (
      "Crie um fotolivro",
      "Transforme um álbum em um livro impresso para ter em mãos.",
    ),
    albumName: "Nosso ano",
    memories: (
      "Memórias em tela cheia",
      "As fotos preenchem a tela e se movem suavemente enquanto você assiste.",
    ),
    memoryVideos: (
      "Compartilhe memórias como vídeos",
      "Transforme uma memória em um vídeo para enviar a quem quiser.",
    ),
    backup: (
      "Veja o progresso do backup",
      "A tela inicial mostra quantas fotos já têm backup.",
    ),
    placeMap: (
      "Veja um lugar no mapa",
      "Abra um lugar e toque no botão do mapa.",
    ),
    details: (
      "Deslize pelos detalhes",
      "Veja os detalhes da próxima foto com um só gesto.",
    ),
    captureDates: (
      "Datas certas ao viajar",
      "As fotos ficam no dia em que você as tirou.",
    ),
    postQuantum: (
      "Criptografia pós-quântica",
      "Prepara o compartilhamento, o login e a transmissão para os computadores quânticos.",
    ),
    battery: (
      "Gasta menos bateria",
      "O Ente usa menos energia quando você não toca na tela.",
    ),
  ),
  "pt_PT": ChangeLogStrings(
    giftStorage: "Ofereça armazenamento grátis",
    signUp: "Registe-se no Ente",
    tapToContinue: "Toque para continuar",
    takeALook: "Dê uma vista de olhos",
    more: "Também nesta atualização",
    summary:
        "Crie fotolivros, veja memórias em ecrã inteiro, partilhe-as como vídeos e muito mais.",
    photobook: (
      "Crie um fotolivro",
      "Transforme um álbum num livro impresso para ter nas mãos.",
    ),
    albumName: "O nosso ano",
    memories: (
      "Memórias em ecrã inteiro",
      "As fotos preenchem o ecrã e movem-se suavemente enquanto vê.",
    ),
    memoryVideos: (
      "Partilhe memórias como vídeos",
      "Transforme uma memória num vídeo para enviar a quem quiser.",
    ),
    backup: (
      "Veja o progresso da cópia",
      "O ecrã principal mostra quantas fotos já têm cópia.",
    ),
    placeMap: (
      "Veja um local no mapa",
      "Abra um local e toque no botão do mapa.",
    ),
    details: (
      "Deslize pelos detalhes",
      "Veja os detalhes da foto seguinte com um só gesto.",
    ),
    captureDates: (
      "Datas certas em viagem",
      "As fotos ficam no dia em que as tirou.",
    ),
    postQuantum: (
      "Encriptação pós-quântica",
      "Prepara a partilha, o início de sessão e a transmissão para os computadores quânticos.",
    ),
    battery: (
      "Gasta menos bateria",
      "O Ente usa menos energia quando não toca no ecrã.",
    ),
  ),
  "ro": ChangeLogStrings(
    giftStorage: "Oferiți spațiu gratuit",
    signUp: "Înregistrați-vă la Ente",
    tapToContinue: "Atingeți pentru a continua",
    takeALook: "Aruncați o privire",
    more: "Tot în această actualizare",
    summary:
        "Creați albume foto tipărite, urmăriți amintiri pe tot ecranul, distribuiți-le ca videoclipuri și multe altele.",
    photobook: (
      "Creați o carte foto",
      "Transformați un album într-o carte tipărită pe care o puteți ține în mână.",
    ),
    albumName: "Anul nostru",
    memories: (
      "Amintiri pe tot ecranul",
      "Fotografiile umplu ecranul și se mișcă lin în timp ce priviți.",
    ),
    memoryVideos: (
      "Distribuiți amintiri ca videoclipuri",
      "Transformați o amintire într-un videoclip pe care îl puteți trimite oricui.",
    ),
    backup: (
      "Vedeți progresul copierii",
      "Ecranul principal arată câte fotografii au copie de rezervă.",
    ),
    placeMap: (
      "Vedeți un loc pe hartă",
      "Deschideți un loc și atingeți butonul hărții.",
    ),
    details: (
      "Glisați între detalii foto",
      "Vedeți detaliile fotografiei următoare cu o glisare.",
    ),
    captureDates: (
      "Date corecte în călătorii",
      "Fotografiile rămân în ziua în care le-ați făcut.",
    ),
    postQuantum: (
      "Criptare post-cuantică",
      "Pregătește distribuirea, conectarea și difuzarea pentru calculatoarele cuantice.",
    ),
    battery: (
      "Consumă mai puțină baterie",
      "Ente folosește mai puțină energie când nu atingeți ecranul.",
    ),
  ),
  "ru": ChangeLogStrings(
    giftStorage: "Подарить бесплатное хранилище",
    signUp: "Зарегистрироваться в Ente",
    tapToContinue: "Нажмите, чтобы продолжить",
    takeALook: "Посмотреть",
    more: "Также в этом обновлении",
    summary:
        "Создавайте фотокниги, смотрите воспоминания на весь экран, делитесь ими в виде видео и не только.",
    photobook: (
      "Создайте фотокнигу",
      "Превратите альбом в печатную книгу, которую можно взять в руки.",
    ),
    albumName: "Наш год",
    memories: (
      "Воспоминания на весь экран",
      "Фото заполняют экран и плавно движутся во время просмотра.",
    ),
    memoryVideos: (
      "Делитесь воспоминаниями в видео",
      "Превратите воспоминание в видео, которое можно отправить кому угодно.",
    ),
    backup: (
      "Следите за копированием",
      "На главном экране видно, сколько фото уже скопировано.",
    ),
    placeMap: (
      "Посмотрите место на карте",
      "Откройте место и нажмите кнопку карты.",
    ),
    details: (
      "Листайте подробности фото",
      "Смотрите подробности следующего фото одним движением.",
    ),
    captureDates: (
      "Верные даты в поездках",
      "Фото остаются в том дне, когда вы их сняли.",
    ),
    postQuantum: (
      "Постквантовое шифрование",
      "Готовит обмен, вход и трансляцию к появлению квантовых компьютеров.",
    ),
    battery: (
      "Бережёт батарею",
      "Ente тратит меньше энергии, когда вы не касаетесь экрана.",
    ),
  ),
  "sv": ChangeLogStrings(
    giftStorage: "Ge bort gratis lagring",
    signUp: "Registrera dig hos Ente",
    tapToContinue: "Tryck för att fortsätta",
    takeALook: "Ta en titt",
    more: "Också i den här uppdateringen",
    summary:
        "Skapa fotoböcker, se minnen i helskärm, dela dem som videor och mer.",
    photobook: (
      "Skapa en fotobok",
      "Gör ett album till en tryckt bok du kan hålla i.",
    ),
    albumName: "Vårt år",
    memories: (
      "Minnen i helskärm",
      "Foton fyller skärmen och rör sig mjukt medan du tittar.",
    ),
    memoryVideos: (
      "Dela minnen som videor",
      "Gör ett minne till en video du kan skicka till vem som helst.",
    ),
    backup: (
      "Följ säkerhetskopieringen",
      "Startskärmen visar hur många foton som är säkerhetskopierade.",
    ),
    placeMap: (
      "Se en plats på kartan",
      "Öppna en plats och tryck på kartknappen.",
    ),
    details: (
      "Svep genom fotouppgifter",
      "Se uppgifterna för nästa foto med ett svep.",
    ),
    captureDates: (
      "Rätt datum på resan",
      "Foton ligger kvar på dagen du tog dem.",
    ),
    postQuantum: (
      "Postkvantkryptering",
      "Gör delning, inloggning och castning redo för kvantdatorer.",
    ),
    battery: (
      "Snålare med batteriet",
      "Ente drar mindre ström när du inte rör skärmen.",
    ),
  ),
  "tr": ChangeLogStrings(
    giftStorage: "Ücretsiz depolama hediye edin",
    signUp: "Ente'ye kaydolun",
    tapToContinue: "Devam etmek için dokunun",
    takeALook: "Göz atın",
    more: "Bu güncellemede ayrıca",
    summary:
        "Fotoğraf kitapları yapın, anıları tam ekran izleyin, video olarak paylaşın ve daha fazlası.",
    photobook: (
      "Fotoğraf kitabı yapın",
      "Bir albümü elinize alabileceğiniz basılı bir kitaba dönüştürün.",
    ),
    albumName: "Bizim yılımız",
    memories: (
      "Tam ekran anılar",
      "Fotoğraflar ekranı doldurur ve siz izlerken yavaşça hareket eder.",
    ),
    memoryVideos: (
      "Anıları video olarak paylaşın",
      "Bir anıyı herkese gönderebileceğiniz bir videoya dönüştürün.",
    ),
    backup: (
      "Yedekleme durumunu görün",
      "Ana ekran kaç fotoğrafın yedeklendiğini gösterir.",
    ),
    placeMap: (
      "Bir yeri haritada görün",
      "Bir yeri açın ve harita düğmesine dokunun.",
    ),
    details: (
      "Fotoğraf ayrıntılarını kaydırın",
      "Sonraki fotoğrafın ayrıntılarını tek kaydırmayla görün.",
    ),
    captureDates: (
      "Seyahatte doğru tarihler",
      "Fotoğraflar çektiğiniz günde kalır.",
    ),
    postQuantum: (
      "Kuantum sonrası şifreleme",
      "Paylaşımı, girişi ve yayınlamayı kuantum bilgisayarlara hazırlar.",
    ),
    battery: (
      "Pilinizi daha az harcar",
      "Ekrana dokunmadığınızda Ente daha az güç kullanır.",
    ),
  ),
  "uk": ChangeLogStrings(
    giftStorage: "Подарувати безплатне сховище",
    signUp: "Зареєструватися в Ente",
    tapToContinue: "Натисніть, щоб продовжити",
    takeALook: "Переглянути",
    more: "Також у цьому оновленні",
    summary:
        "Створюйте фотокниги, дивіться спогади на весь екран, діліться ними як відео та багато іншого.",
    photobook: (
      "Створіть фотокнигу",
      "Перетворіть альбом на друковану книгу, яку можна взяти в руки.",
    ),
    albumName: "Наш рік",
    memories: (
      "Спогади на весь екран",
      "Фото заповнюють екран і плавно рухаються під час перегляду.",
    ),
    memoryVideos: (
      "Діліться спогадами як відео",
      "Перетворіть спогад на відео, яке можна надіслати будь-кому.",
    ),
    backup: (
      "Стежте за копіюванням",
      "На головному екрані видно, скільки фото вже скопійовано.",
    ),
    placeMap: (
      "Перегляньте місце на мапі",
      "Відкрийте місце й торкніться кнопки мапи.",
    ),
    details: (
      "Гортайте подробиці фото",
      "Дивіться подробиці наступного фото одним рухом.",
    ),
    captureDates: (
      "Правильні дати в подорожах",
      "Фото залишаються в тому дні, коли ви їх зняли.",
    ),
    postQuantum: (
      "Постквантове шифрування",
      "Готує обмін, вхід і трансляцію до появи квантових комп’ютерів.",
    ),
    battery: (
      "Береже батарею",
      "Ente витрачає менше енергії, коли ви не торкаєтеся екрана.",
    ),
  ),
  "vi": ChangeLogStrings(
    giftStorage: "Tặng dung lượng miễn phí",
    signUp: "Đăng ký Ente",
    tapToContinue: "Nhấn để tiếp tục",
    takeALook: "Xem thử",
    more: "Cũng có trong bản cập nhật này",
    summary:
        "Tạo sách ảnh, xem kỷ niệm toàn màn hình, chia sẻ dưới dạng video và nhiều hơn nữa.",
    photobook: (
      "Tạo sách ảnh",
      "Biến album thành cuốn sách in bạn có thể cầm trên tay.",
    ),
    albumName: "Năm của chúng ta",
    memories: (
      "Kỷ niệm toàn màn hình",
      "Ảnh lấp đầy màn hình và chuyển động nhẹ nhàng khi bạn xem.",
    ),
    memoryVideos: (
      "Chia sẻ kỷ niệm dưới dạng video",
      "Biến kỷ niệm thành video để gửi cho bất kỳ ai.",
    ),
    backup: (
      "Xem tiến trình sao lưu",
      "Màn hình chính cho biết bao nhiêu ảnh đã được sao lưu.",
    ),
    placeMap: (
      "Xem địa điểm trên bản đồ",
      "Mở một địa điểm rồi chạm vào nút bản đồ.",
    ),
    details: (
      "Vuốt xem chi tiết ảnh",
      "Xem chi tiết của ảnh tiếp theo chỉ với một lần vuốt.",
    ),
    captureDates: ("Đúng ngày khi đi xa", "Ảnh vẫn ở đúng ngày bạn đã chụp."),
    postQuantum: (
      "Mã hóa hậu lượng tử",
      "Giúp việc chia sẻ, đăng nhập và phát lên TV sẵn sàng cho máy tính lượng tử.",
    ),
    battery: (
      "Đỡ tốn pin hơn",
      "Ente dùng ít điện hơn khi bạn không chạm vào màn hình.",
    ),
  ),
  "zh_CN": ChangeLogStrings(
    giftStorage: "赠送免费存储空间",
    signUp: "注册 Ente",
    tapToContinue: "点击继续",
    takeALook: "去看看",
    more: "本次更新还有",
    summary: "制作照片书、全屏观看回忆、将回忆分享为视频，还有更多新功能。",
    photobook: ("制作照片书", "把相册变成一本可以捧在手中的印刷书。"),
    albumName: "我们的一年",
    memories: ("全屏回忆", "照片铺满屏幕，并在观看时轻轻移动。"),
    memoryVideos: ("将回忆分享为视频", "把回忆变成视频，发送给任何人。"),
    backup: ("查看备份进度", "主屏幕会显示已备份多少张照片。"),
    placeMap: ("在地图上查看地点", "打开一个地点，然后点按地图按钮。"),
    details: ("滑动查看照片详情", "轻轻一滑，即可查看下一张照片的详情。"),
    captureDates: ("旅途中日期依然准确", "照片会留在您拍摄的那一天。"),
    postQuantum: ("后量子加密", "让共享、登录和投放为量子计算机时代做好准备。"),
    battery: ("更省电", "您不触碰屏幕时，Ente 耗电更少。"),
  ),
  "zh_TW": ChangeLogStrings(
    giftStorage: "贈送免費儲存空間",
    signUp: "註冊 Ente",
    tapToContinue: "輕點繼續",
    takeALook: "去看看",
    more: "本次更新還有",
    summary: "製作相片書、全螢幕觀看回憶、將回憶分享為影片，還有更多新功能。",
    photobook: ("製作相片書", "把相簿變成一本可以捧在手中的印刷書。"),
    albumName: "我們的一年",
    memories: ("全螢幕回憶", "照片填滿螢幕，並在觀看時輕輕移動。"),
    memoryVideos: ("將回憶分享為影片", "把回憶變成影片，傳送給任何人。"),
    backup: ("查看備份進度", "主畫面會顯示已備份多少張照片。"),
    placeMap: ("在地圖上查看地點", "開啟一個地點，然後點按地圖按鈕。"),
    details: ("滑動查看照片詳細資料", "輕輕一滑，即可查看下一張照片的詳細資料。"),
    captureDates: ("旅途中日期依然正確", "照片會留在您拍攝的那一天。"),
    postQuantum: ("後量子加密", "讓分享、登入和投放為量子電腦時代做好準備。"),
    battery: ("更省電", "您不觸碰螢幕時，Ente 耗電更少。"),
  ),
};
