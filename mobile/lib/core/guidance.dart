/// General, non-chemical guidance per class. Deliberately contains NO pesticide names or dosages.
/// `reviewed` must only be set to true after a regional agronomist signs off the text.
class Guidance {
  const Guidance(this.summary, this.steps, {this.reviewed = false});
  final String summary;
  final List<String> steps;
  final bool reviewed;
}

const _common = [
  'Confirm the diagnosis with an extension officer or agronomist.',
  'Ask them which control options are approved in your area.',
];

const guidance = <String, Guidance>{
  'tomato_healthy': Guidance('No disease signs were recognised on this leaf.', [
    'Keep monitoring regularly, especially after rain or humid nights.',
  ]),
  'tomato_late_blight': Guidance('Late blight spreads quickly in cool, wet weather.', [
    'Remove badly affected leaves and keep them out of compost.',
    'Avoid overhead watering; water at the base early in the day.',
    ..._common,
  ]),
  'tomato_early_blight': Guidance('Early blight usually starts on older, lower leaves.', [
    'Remove affected lower leaves and improve air flow between plants.',
    'Mulch to reduce soil splash onto leaves.',
    ..._common,
  ]),
  'tomato_bacterial_spot': Guidance('Bacterial spot spreads with splashing water and handling wet plants.', [
    'Avoid working among plants while they are wet.',
    'Avoid overhead irrigation.',
    ..._common,
  ]),
  'tomato_leaf_mold': Guidance('Leaf mold favours high humidity, often in protected cultivation.', [
    'Improve ventilation and reduce humidity where possible.',
    ..._common,
  ]),
  'tomato_mosaic_virus': Guidance('Mosaic viruses spread through handling, tools and infected material.', [
    'Wash hands and disinfect tools after handling suspect plants.',
    ..._common,
  ]),
  'tomato_septoria_leaf_spot': Guidance('Septoria leaf spot spreads by splashing water.', [
    'Remove spotted lower leaves; avoid overhead watering.',
    ..._common,
  ]),
  'tomato_spider_mites': Guidance('Spider mites thrive in hot, dry conditions.', [
    'Check leaf undersides for fine webbing and tiny mites.',
    ..._common,
  ]),
  'tomato_target_spot': Guidance('Target spot is favoured by warm, humid conditions.', [
    'Remove affected leaves and improve air flow.',
    ..._common,
  ]),
  'tomato_yellow_leaf_curl_virus': Guidance('This virus is spread by whiteflies.', [
    'Check for whiteflies on leaf undersides.',
    ..._common,
  ]),
};
