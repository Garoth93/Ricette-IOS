import Foundation

/// Indicative nutrition values of the seed pool, per 100 g of edible part
/// (approximate values from public food composition tables, e.g. CREA and
/// USDA). One line per seed ingredient, matched by name:
/// `name|kcal|protein g|carbs g|fat g|grams of one unit`
/// The last column is the weight of one unit of the ingredient's default
/// counted unit (one egg, one clove, one slice…); empty for g/ml entries.
/// The user can override every value per ingredient.
enum NutritionTable {
    static let lines = """
    Farina 00|340|11|72|1.4|
    Farina 0|345|11.5|71|1.5|
    Farina Manitoba|350|13.5|69|1.6|
    Farina integrale|320|12.5|62|2.5|
    Farina di farro|335|14|65|2.5|
    Farina di segale|325|9|70|1.7|
    Farina di riso|360|6|80|1.4|
    Farina di mais (fioretto)|360|8.7|76|2.7|
    Farina di grano saraceno|335|12.5|70|3|
    Farina di ceci|370|22|58|6.5|
    Farina di mandorle|600|21|10|52|
    Farina di cocco|430|18|60|14|
    Semola rimacinata|350|12.5|72|1.5|
    Semolino|350|12|72|1.2|
    Polenta istantanea|360|8.5|78|1.5|
    Amido di mais (maizena)|370|0.3|91|0.1|
    Fecola di patate|350|0.1|86|0.1|
    Fiocchi d'avena|370|13|60|7|
    Pangrattato|380|12|73|4|
    Crusca|250|15|27|5|
    Cous cous|360|13|73|1|
    Bulgur|340|12|69|1.3|
    Quinoa|370|14|64|6|
    Orzo perlato|350|10|78|1.2|
    Farro|340|15|67|2.5|
    Miglio|375|11|73|4|
    Riso Carnaroli|355|7|80|0.6|
    Riso Arborio|355|7|80|0.6|
    Riso Basmati|355|8|78|0.8|
    Riso integrale|360|7.5|76|2.7|
    Riso Venere|350|8|74|2.5|
    Spaghetti|355|13|71|1.5|
    Penne|355|13|71|1.5|
    Fusilli|355|13|71|1.5|
    Rigatoni|355|13|71|1.5|
    Paccheri|355|13|71|1.5|
    Linguine|355|13|71|1.5|
    Tagliatelle|365|14|68|3.5|
    Lasagne (sfoglie)|365|14|68|3.5|
    Gnocchi di patate|150|4|32|0.5|
    Pasta all'uovo|365|14|68|3.5|
    Pasta corta|355|13|71|1.5|
    Pastina|355|13|71|1.5|
    Pane|270|8.5|55|1.5|
    Pane raffermo|290|9|60|1.5|
    Pane in cassetta|265|8|48|4.5|25
    Pancarré|265|8|48|4.5|25
    Piadina|320|8|50|10|100
    Tortillas|300|8|50|7|40
    Pasta sfoglia (rotolo)|400|6|40|24|230
    Pasta brisée (rotolo)|410|6|45|23|230
    Pasta frolla|460|6|60|22|
    Pasta per pizza|250|7.5|50|2.5|
    Grissini|410|12|68|9|6
    Crackers|430|10|70|12|
    Fette biscottate|410|11|75|6|10
    Biscotti secchi|430|7|75|11|
    Savoiardi|390|8|80|4|12
    Amaretti|450|8|75|13|10
    Uova|130|12.5|0.7|9|55
    Tuorli|325|16|0.5|29|18
    Albumi|45|11|0.7|0|35
    Latte intero|64|3.3|4.9|3.6|
    Latte parzialmente scremato|46|3.4|5|1.5|
    Latte vegetale|40|1.5|5|1.5|
    Panna fresca|340|2.3|3|35|
    Panna da cucina|200|2.7|4|20|
    Burro|750|0.8|0.5|83|
    Burro chiarificato|880|0.3|0|99.5|
    Yogurt bianco|65|3.5|4.5|3.5|
    Yogurt greco|95|9|4|5|
    Mascarpone|450|5|3|47|
    Ricotta|145|9|3.5|11|
    Mozzarella|250|18|1|19|
    Mozzarella di bufala|290|17|0.5|24|
    Burrata|330|15|1|30|125
    Stracchino|300|18|0.5|25|
    Gorgonzola|330|19|0.5|28|
    Parmigiano Reggiano|395|33|0|28|
    Grana Padano|390|33|0|29|
    Pecorino romano|390|28|0.2|31|
    Provola affumicata|330|25|1|25|
    Scamorza|330|25|1|25|
    Fontina|345|25|0.8|27|
    Asiago|360|28|1|27|
    Emmental|380|29|0.5|29|
    Feta|265|14|4|21|
    Formaggio spalmabile|250|6|4|24|
    Latte condensato|325|8|55|8.5|
    Panna acida|200|2.5|3.5|20|
    Kefir|60|3.5|4.5|3|
    Zucchero|395|0|100|0|
    Zucchero di canna|380|0|98|0|
    Zucchero a velo|395|0|100|0|
    Miele|305|0.4|82|0|
    Sciroppo d'acero|260|0|67|0|
    Lievito per dolci (bustina)|80|0|20|0|16
    Lievito per dolci|80|0|20|0|
    Lievito di birra fresco (cubetto)|100|12|6|1|25
    Lievito di birra fresco|100|12|6|1|
    Lievito di birra secco|325|40|40|7|
    Lievito madre|240|8|48|1.2|
    Bicarbonato|0|0|0|0|
    Cremor tartaro|260|0|62|0|
    Vanillina (bustina)|390|0|98|0|0.5
    Baccello di vaniglia|290|0|13|0|3
    Estratto di vaniglia|290|0|13|0|
    Cacao amaro|360|20|11|21|
    Cioccolato fondente|550|6|50|35|
    Cioccolato al latte|545|7|57|32|
    Cioccolato bianco|540|6|58|31|
    Gocce di cioccolato|500|5|60|27|
    Gelatina in fogli|340|85|0|0.1|2
    Agar agar|300|6|80|0.3|
    Cocco rapé|660|7|7|65|
    Uvetta|300|3|75|0.5|
    Canditi|320|0.4|80|0.2|
    Marmellata|250|0.4|60|0.1|
    Crema di nocciole|540|6|57|31|
    Colorante alimentare|0|0|0|0|
    Zenzero candito|340|0.1|87|0.2|
    Mandorle|600|22|5|54|
    Mandorle a lamelle|600|22|5|54|
    Nocciole|650|14|6|61|
    Noci|680|15|5|65|
    Pistacchi|600|20|8|50|
    Pinoli|670|14|4|68|
    Anacardi|600|18|27|46|
    Arachidi|600|26|8|50|
    Burro di arachidi|600|25|13|50|
    Semi di sesamo|590|18|10|50|
    Semi di girasole|590|21|10|51|
    Semi di zucca|560|30|5|46|
    Semi di lino|530|18|2|42|
    Semi di chia|490|17|8|31|
    Semi di papavero|525|18|12|42|
    Datteri|280|2.5|65|0.4|8
    Fichi secchi|250|3.5|58|1|20
    Albicocche secche|240|3.5|55|0.5|8
    Prugne secche|220|2.2|55|0.5|8
    Olio extravergine d'oliva|900|0|0|100|
    Olio di semi|900|0|0|100|
    Olio di cocco|900|0|0|100|
    Strutto|900|0|0|100|
    Margarina|720|0.2|0.7|80|
    Aceto di vino|5|0|0.5|0|
    Aceto balsamico|90|0.5|17|0|
    Aceto di mele|20|0|1|0|
    Succo di limone|25|0.4|7|0.2|
    Salsa di soia|55|8|5|0.5|
    Passata di pomodoro|30|1.3|5|0.2|
    Pomodori pelati|22|1.2|3.5|0.2|
    Polpa di pomodoro|25|1.2|4|0.2|
    Concentrato di pomodoro|85|4.5|15|0.4|
    Pomodori secchi|260|14|45|3|
    Brodo vegetale|6|0.3|1|0.1|
    Brodo di carne|10|1.5|0.5|0.3|
    Dado da brodo|250|10|20|15|10
    Maionese|680|1.5|1|75|
    Senape|90|5|6|5|
    Ketchup|110|1.3|25|0.2|
    Pesto alla genovese|500|5|6|50|
    Capperi|25|2.5|4|0.9|
    Olive nere|230|1.6|4|23|
    Olive verdi|145|1|4|15|
    Acciughe sott'olio|210|29|0|10|4
    Tonno in scatola|190|25|0|10|
    Tahina|595|17|21|54|
    Latte di cocco|200|2|3|21|
    Salsa Worcestershire|80|0|20|0|
    Tabasco|10|0.5|1|0.5|
    Ceci (lessati)|130|7|18|2.5|
    Ceci secchi|340|20|50|6|
    Fagioli borlotti (lessati)|110|7|17|0.6|
    Fagioli cannellini (lessati)|100|7|16|0.5|
    Fagioli neri (lessati)|130|9|24|0.5|
    Fagioli secchi|310|22|47|1.5|
    Lenticchie|320|23|51|2.5|
    Lenticchie rosse decorticate|340|24|55|2|
    Piselli|75|5.5|10|0.4|
    Fave|70|5|8|0.5|
    Edamame|120|11|9|5|
    Tofu|120|13|1.5|7|
    Tempeh|190|19|9|11|
    Sale fino|0|0|0|0|
    Sale grosso|0|0|0|0|
    Pepe nero|250|10|64|3|
    Pepe bianco|300|10|69|2|
    Noce moscata|525|6|49|36|
    Peperoncino|40|2|9|0.4|5
    Peperoncino in polvere|280|13|50|14|
    Paprika|280|14|54|13|
    Paprika affumicata|280|14|54|13|
    Curry|325|14|56|14|
    Curcuma|310|10|65|3|
    Cumino|375|18|44|22|
    Cannella|250|4|80|1.2|
    Chiodi di garofano|275|6|66|13|0.1
    Zenzero fresco|80|1.8|18|0.8|
    Zenzero in polvere|335|9|72|4|
    Zafferano (bustina)|310|11|65|6|0.1
    Pistilli di zafferano|310|11|65|6|0.05
    Origano|265|9|69|4|
    Timo|100|5.5|24|1.7|1
    Rosmarino|130|3.3|21|6|2
    Salvia|315|11|61|13|0.5
    Alloro|310|7.6|75|8|0.2
    Basilico|25|3.2|2.7|0.6|0.5
    Prezzemolo|35|3|6|0.8|30
    Prezzemolo tritato|35|3|6|0.8|
    Menta|45|3.8|8|0.9|0.3
    Erba cipollina|30|3.3|4.4|0.7|
    Aneto|45|3.5|7|1.1|
    Coriandolo fresco|25|2.1|3.7|0.5|30
    Maggiorana|270|12.7|60|7|
    Finocchietto|300|9|58|5|
    Semi di finocchio|345|16|52|15|
    Anice stellato|340|18|50|16|1
    Cardamomo|310|11|68|7|0.2
    Bacche di ginepro|350|4|70|16|0.1
    Aglio|135|6|28|0.5|5
    Aglio in polvere|330|17|72|0.7|
    Cipolla|28|1|6|0.1|120
    Cipolla rossa|30|1|6.5|0.1|120
    Cipollotto|30|1.8|6|0.2|25
    Scalogno|70|2.5|16|0.1|30
    Porro|35|2|7|0.3|150
    Carota|35|1|7.5|0.2|80
    Sedano|20|1|3|0.2|50
    Patate|80|2|18|0.1|
    Patata|80|2|18|0.1|180
    Patate dolci|85|1.6|20|0.1|
    Zucchine|15|1.3|1.4|0.1|
    Zucchina|15|1.3|1.4|0.1|200
    Melanzana|20|1.1|2.6|0.1|300
    Peperone|25|0.9|4.2|0.3|200
    Pomodori|20|1|3.5|0.2|
    Pomodoro|20|1|3.5|0.2|120
    Pomodorini|22|1.2|3.5|0.3|
    Cetriolo|15|0.7|2|0.1|250
    Lattuga|17|1.4|2.2|0.4|300
    Rucola|28|2.6|3.9|0.3|
    Spinaci|30|3.4|3|0.7|
    Bietole|20|1.3|2.8|0.1|
    Cavolfiore|25|3.2|2.7|0.2|600
    Broccoli|30|3|3|0.4|
    Cavolo cappuccio|20|1.4|3.5|0.1|
    Cavolo nero|40|3|5|0.5|
    Verza|25|2.1|4|0.1|
    Cavolini di Bruxelles|40|4|4|0.5|
    Carciofi|35|2.7|2.5|0.2|100
    Asparagi|25|3.6|3.3|0.2|
    Finocchio|15|1.2|1|0|250
    Funghi champignon|22|3.6|1|0.3|
    Funghi porcini|30|4|1|0.7|
    Funghi porcini secchi|300|30|28|3|
    Zucca|20|1|4|0.1|
    Radicchio|15|1.4|1.6|0.1|200
    Fagiolini|25|2|3|0.1|
    Mais dolce|90|3|19|1.2|
    Barbabietola|35|1.5|8|0.1|120
    Ravanelli|15|0.8|2|0.1|10
    Avocado|200|2|1|20|150
    Germogli di soia|50|6|4|1.4|
    Limone|11|0.6|2.3|0|100
    Scorza di limone|50|1.5|16|0.3|5
    Lime|30|0.7|10|0.2|60
    Arancia|35|0.7|8|0.2|180
    Succo d'arancia|40|0.6|9|0.1|
    Mandarino|50|0.8|13|0.3|70
    Mela|50|0.3|12|0.1|160
    Pera|55|0.3|13|0.1|160
    Banana|90|1.2|20|0.3|120
    Fragole|30|0.9|5.3|0.4|
    Lamponi|35|1|6.5|0.6|
    Mirtilli|45|0.8|9|0.3|
    Frutti di bosco|40|0.9|8|0.4|
    Ciliegie|40|0.8|9|0.1|
    Pesca|30|0.8|6|0.1|150
    Albicocche|30|0.4|7|0.1|40
    Prugne|45|0.5|10|0.1|40
    Uva|65|0.5|16|0.1|
    Kiwi|45|1.2|9|0.6|80
    Ananas|40|0.5|10|0.1|
    Mango|60|0.8|14|0.4|250
    Melone|35|0.8|7.5|0.2|
    Anguria|16|0.4|3.7|0|
    Fichi|50|0.9|11|0.2|50
    Melograno|70|0.5|16|0.2|200
    Cocco|360|3.5|9.4|35|
    Petto di pollo|100|23|0|1|
    Cosce di pollo|180|18|0|12|120
    Pollo intero|170|19|0|10|
    Tacchino|110|24|0|1.2|
    Macinato di manzo|200|19|0|14|
    Macinato misto|230|18|0|17|
    Manzo|130|21|0|5|
    Fettine di vitello|100|21|0|1.5|
    Arrosto di vitello|110|20|0|3|
    Maiale|150|21|0|7|
    Lonza di maiale|130|22|0|4.5|
    Costine di maiale|280|17|0|23|
    Salsiccia|300|15|1|26|
    Agnello|160|20|0|9|
    Coniglio|120|21|0|4|
    Pancetta|450|14|0|43|
    Guanciale|650|8|0|69|
    Prosciutto crudo|270|26|0|18|
    Prosciutto cotto|215|20|0.8|14.5|
    Speck|300|28|0.5|20|
    Mortadella|290|15|1|25|
    Salame|400|26|1|33|
    Bresaola|150|32|0.5|2.5|
    Würstel|270|13|2|23|50
    Salmone|185|18.5|0|12|
    Salmone affumicato|150|25|0|4.5|
    Merluzzo|70|17|0|0.3|
    Baccalà|95|21|0|1|
    Orata|120|20|0|4|300
    Branzino|100|17|0|3|300
    Pesce spada|110|19|1|4|
    Tonno fresco|160|22|0|8|
    Gamberi|85|18|0|1|
    Gamberetti|85|18|0|1|
    Calamari|75|13|1|2|
    Seppie|75|14|0.7|1.5|
    Polpo|60|11|1.5|1|
    Cozze|85|12|3.5|2.5|
    Vongole|70|10|2.5|2.5|
    Alici fresche|95|17|1.5|2.6|
    Acqua|0|0|0|0|
    Acqua frizzante|0|0|0|0|
    Vino bianco|70|0.1|0.6|0|
    Vino rosso|75|0.2|0.2|0|
    Birra|35|0.3|3.5|0|
    Marsala|150|0.1|14|0|
    Rum|230|0|0|0|
    Liquore|300|0|30|0|
    Caffè|2|0.1|0|0|
    Caffè solubile|350|12|75|0.5|
    Tè|1|0|0.2|0|2
    Ghiaccio|0|0|0|0|
    """
}
