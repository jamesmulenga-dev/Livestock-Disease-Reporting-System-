// Disease reference data for the Disease Guide and Symptom Checker.
//
// General information only. It supports early recognition and reporting; it is
// not a diagnosis. Content should be reviewed by a veterinary officer.

class Disease {
  final String name;
  final List<String> species;
  final String severity; // Low, Medium, High
  final bool reportImmediately;
  final List<String> symptoms;
  final String summary;
  final String advice;

  const Disease({
    required this.name,
    required this.species,
    required this.severity,
    required this.reportImmediately,
    required this.symptoms,
    required this.summary,
    required this.advice,
  });
}

const List<String> kDiseaseSpecies = ['Cattle', 'Pigs', 'Goats', 'Sheep', 'Poultry'];

const List<Disease> kDiseases = [
  Disease(
    name: 'East Coast Fever',
    species: ['Cattle'],
    severity: 'High',
    reportImmediately: true,
    symptoms: ['Fever', 'Swollen lymph nodes', 'Loss of appetite', 'Difficulty breathing', 'Coughing', 'Nasal discharge', 'Weight loss', 'Depression / weakness'],
    summary: 'A tick-borne disease of cattle that causes high fever, swollen lymph nodes and breathing problems. It can kill quickly if not treated.',
    advice: 'Control ticks by regular dipping or spraying. Call a veterinary officer for treatment. Isolate sick animals.',
  ),
  Disease(
    name: 'Foot and Mouth Disease',
    species: ['Cattle', 'Pigs', 'Goats', 'Sheep'],
    severity: 'High',
    reportImmediately: true,
    symptoms: ['Fever', 'Blisters or ulcers (mouth / feet)', 'Drooling / excess saliva', 'Lameness', 'Loss of appetite', 'Depression / weakness'],
    summary: 'A highly contagious viral disease. Animals develop blisters in the mouth and on the feet, drool, and are reluctant to eat or walk.',
    advice: 'Isolate sick animals, do not move or sell them, and report to your camp officer immediately. Movement of animals is usually restricted.',
  ),
  Disease(
    name: 'Anthrax',
    species: ['Cattle', 'Goats', 'Sheep'],
    severity: 'High',
    reportImmediately: true,
    symptoms: ['Sudden death', 'Fever', 'Bleeding from body openings', 'Bloating', 'Depression / weakness'],
    summary: 'A bacterial disease that often causes sudden death, sometimes with bleeding from the nose, mouth or anus. It can infect people.',
    advice: 'Do not open or skin the carcass and do not eat the meat. Report to your camp officer immediately. Annual vaccination protects animals.',
  ),
  Disease(
    name: 'Lumpy Skin Disease',
    species: ['Cattle'],
    severity: 'High',
    reportImmediately: true,
    symptoms: ['Fever', 'Skin nodules / lesions', 'Swollen lymph nodes', 'Nasal discharge', 'Eye discharge', 'Loss of appetite', 'Lameness'],
    summary: 'A viral disease spread by biting insects. Firm nodules appear on the skin, with fever and swollen lymph nodes.',
    advice: 'Isolate sick animals, do not move or sell them, and report to your camp officer immediately. Vaccination and insect control help prevent it.',
  ),
  Disease(
    name: 'Blackleg',
    species: ['Cattle', 'Sheep'],
    severity: 'High',
    reportImmediately: false,
    symptoms: ['Sudden death', 'Fever', 'Lameness', 'Swollen limb / muscle', 'Depression / weakness', 'Loss of appetite'],
    summary: 'A bacterial disease, mostly in young cattle. Animals may die suddenly or develop hot, swollen muscles and lameness.',
    advice: 'Call a veterinary officer. Do not open the carcass. Vaccinate young animals before the rainy season.',
  ),
  Disease(
    name: 'Brucellosis',
    species: ['Cattle', 'Goats', 'Sheep', 'Pigs'],
    severity: 'Medium',
    reportImmediately: false,
    symptoms: ['Abortion', 'Weight loss', 'Lameness'],
    summary: 'A bacterial disease that causes abortion, usually late in pregnancy, and lower fertility. It can infect people through raw milk and birth fluids.',
    advice: 'Handle aborted material with gloves, isolate the animal, and do not drink raw milk. Ask your veterinary officer about testing.',
  ),
  Disease(
    name: 'Heartwater',
    species: ['Cattle', 'Goats', 'Sheep'],
    severity: 'High',
    reportImmediately: false,
    symptoms: ['Fever', 'Nervous signs (tremors, circling, paralysis)', 'Difficulty breathing', 'Depression / weakness', 'Sudden death', 'Loss of appetite', 'Diarrhoea'],
    summary: 'A tick-borne disease causing fever, nervous signs such as circling or tremors, and sometimes sudden death.',
    advice: 'Call a veterinary officer urgently, since treatment works best early. Control ticks.',
  ),
  Disease(
    name: 'Contagious Bovine Pleuropneumonia (CBPP)',
    species: ['Cattle'],
    severity: 'High',
    reportImmediately: true,
    symptoms: ['Coughing', 'Difficulty breathing', 'Fever', 'Nasal discharge', 'Weight loss', 'Loss of appetite', 'Depression / weakness'],
    summary: 'A contagious lung disease of cattle with coughing, laboured breathing and weight loss.',
    advice: 'Isolate sick animals, do not move or sell them, and report to your camp officer immediately.',
  ),
  Disease(
    name: 'Trypanosomosis (Nagana)',
    species: ['Cattle', 'Goats', 'Sheep', 'Pigs'],
    severity: 'Medium',
    reportImmediately: false,
    symptoms: ['Fever', 'Weight loss', 'Pale gums / anaemia', 'Depression / weakness', 'Loss of appetite', 'Swollen lymph nodes', 'Abortion'],
    summary: 'Spread by tsetse flies. Causes fever, anaemia and progressive weight loss.',
    advice: 'Call a veterinary officer for treatment. Control tsetse flies and avoid grazing in infested areas.',
  ),
  Disease(
    name: 'Worm Infestation',
    species: ['Cattle', 'Goats', 'Sheep'],
    severity: 'Low',
    reportImmediately: false,
    symptoms: ['Weight loss', 'Diarrhoea', 'Pale gums / anaemia', 'Swelling under the jaw', 'Depression / weakness', 'Loss of appetite'],
    summary: 'Internal parasites cause weight loss, diarrhoea and anaemia. A swollen area under the jaw (bottle jaw) is a common sign.',
    advice: 'Deworm on a schedule advised by your veterinary officer. Rotate grazing.',
  ),
  Disease(
    name: 'African Swine Fever',
    species: ['Pigs'],
    severity: 'High',
    reportImmediately: true,
    symptoms: ['Fever', 'Loss of appetite', 'Red or purple skin', 'Sudden death', 'Bloody diarrhoea', 'Abortion', 'Depression / weakness', 'Difficulty breathing', 'Coughing'],
    summary: 'A viral disease of pigs with no vaccine or cure. Causes high fever, red or purple skin and sudden deaths.',
    advice: 'Isolate sick animals, do not move or sell them, and report to your camp officer immediately. Keep pigs enclosed and do not feed them swill.',
  ),
  Disease(
    name: 'Swine Dysentery',
    species: ['Pigs'],
    severity: 'Medium',
    reportImmediately: false,
    symptoms: ['Bloody diarrhoea', 'Diarrhoea', 'Loss of appetite', 'Weight loss', 'Depression / weakness'],
    summary: 'A bacterial disease of the large intestine. Causes diarrhoea with blood or mucus and poor growth.',
    advice: 'Call a veterinary officer for treatment. Keep pens clean and isolate sick pigs.',
  ),
  Disease(
    name: 'Greasy Pig Disease',
    species: ['Pigs'],
    severity: 'Medium',
    reportImmediately: false,
    symptoms: ['Skin nodules / lesions', 'Loss of appetite', 'Depression / weakness', 'Weight loss'],
    summary: 'A skin infection mainly in piglets. Skin turns greasy, dark and cracked, and piglets stop feeding.',
    advice: 'Keep pens clean and dry. Ask your veterinary officer about treatment.',
  ),
  Disease(
    name: 'Peste des Petits Ruminants (PPR)',
    species: ['Goats', 'Sheep'],
    severity: 'High',
    reportImmediately: true,
    symptoms: ['Fever', 'Nasal discharge', 'Eye discharge', 'Blisters or ulcers (mouth / feet)', 'Diarrhoea', 'Coughing', 'Difficulty breathing', 'Loss of appetite', 'Abortion', 'Depression / weakness'],
    summary: 'A viral disease of goats and sheep. Causes fever, discharge from the nose and eyes, mouth sores, diarrhoea and breathing problems.',
    advice: 'Isolate sick animals, do not move or sell them, and report to your camp officer immediately. Vaccination is available.',
  ),
  Disease(
    name: 'Orf (Contagious Ecthyma)',
    species: ['Goats', 'Sheep'],
    severity: 'Low',
    reportImmediately: false,
    symptoms: ['Skin nodules / lesions', 'Blisters or ulcers (mouth / feet)', 'Loss of appetite', 'Drooling / excess saliva'],
    summary: 'A viral disease causing scabby sores around the mouth and lips, mostly in young animals. It can infect people.',
    advice: 'Wear gloves when handling affected animals. It usually heals within weeks. Separate lambs and kids that cannot suckle.',
  ),
  Disease(
    name: 'Newcastle Disease',
    species: ['Poultry'],
    severity: 'High',
    reportImmediately: true,
    symptoms: ['Nervous signs (tremors, circling, paralysis)', 'Diarrhoea', 'Coughing', 'Difficulty breathing', 'Drop in egg production', 'Sudden death', 'Depression / weakness', 'Nasal discharge'],
    summary: 'A viral disease of chickens. Causes breathing problems, greenish diarrhoea, twisted necks and many sudden deaths.',
    advice: 'Isolate sick animals, do not move or sell them, and report to your camp officer immediately. Vaccinate flocks regularly.',
  ),
  Disease(
    name: 'Avian Influenza',
    species: ['Poultry'],
    severity: 'High',
    reportImmediately: true,
    symptoms: ['Sudden death', 'Swollen face or head', 'Drop in egg production', 'Difficulty breathing', 'Depression / weakness', 'Diarrhoea', 'Red or purple skin'],
    summary: 'A viral disease of birds. Causes sudden deaths, swollen face and head, a drop in egg production and purple discolouration of the comb.',
    advice: 'Isolate sick animals, do not move or sell them, and report to your camp officer immediately. Do not handle sick or dead birds with bare hands.',
  ),
  Disease(
    name: 'Fowl Pox',
    species: ['Poultry'],
    severity: 'Medium',
    reportImmediately: false,
    symptoms: ['Skin nodules / lesions', 'Blisters or ulcers (mouth / feet)', 'Loss of appetite', 'Drop in egg production', 'Eye discharge'],
    summary: 'A viral disease spread by mosquitoes and contact. Scabs form on the comb, face and wattles, or sores in the mouth.',
    advice: 'Vaccinate healthy birds. Control mosquitoes. Isolate affected birds.',
  ),
  Disease(
    name: 'Gumboro (Infectious Bursal Disease)',
    species: ['Poultry'],
    severity: 'Medium',
    reportImmediately: false,
    symptoms: ['Diarrhoea', 'Depression / weakness', 'Sudden death', 'Loss of appetite', 'Weight loss'],
    summary: 'A viral disease of young chicks. Causes watery diarrhoea, ruffled feathers and sudden deaths.',
    advice: 'Vaccinate chicks on schedule and keep houses clean. Call a veterinary officer.',
  ),
  Disease(
    name: 'Coccidiosis',
    species: ['Poultry'],
    severity: 'Medium',
    reportImmediately: false,
    symptoms: ['Bloody diarrhoea', 'Depression / weakness', 'Weight loss', 'Sudden death', 'Loss of appetite', 'Pale gums / anaemia'],
    summary: 'A parasite disease of the gut, common in damp, crowded houses. Causes bloody droppings and weakness in young birds.',
    advice: 'Keep litter dry, avoid overcrowding, and ask your veterinary officer for treatment.',
  ),
];