// SPM 1119/3 question bank — structure with placeholder items.
// The real items get pasted in to replace the PLACEHOLDER ones.
// All exam wording is fixed in code: "AI where judgement matters,
// code where fairness matters."

class Part1Set {
  final String theme;
  final List<String> questions; // 3 personal questions, official wording
  const Part1Set({required this.theme, required this.questions});
}

class Part2Card {
  final String topic;
  final List<String> prompts; // 4 "You should say..." prompts
  const Part2Card({required this.topic, required this.prompts});
}

class Part3Task {
  final String situation;
  final List<String> options; // mind map of 6 options
  const Part3Task({required this.situation, required this.options});
}

const part1Sets = [
  Part1Set(
    theme: 'People & Culture',
    questions: [
      'PLACEHOLDER: Tell me about a person in your family you admire.',
      'PLACEHOLDER: What do you enjoy doing with your friends?',
      'PLACEHOLDER: How do you celebrate festivals with your family?',
    ],
  ),
  Part1Set(
    theme: 'Health & Environment',
    questions: [
      'PLACEHOLDER: What do you do to stay healthy?',
      'PLACEHOLDER: How can students help protect the environment?',
      'PLACEHOLDER: Tell me about a sport or exercise you enjoy.',
    ],
  ),
  Part1Set(
    theme: 'School Life',
    questions: [
      'PLACEHOLDER: What is your favourite subject at school?',
      'PLACEHOLDER: Tell me about a teacher who has influenced you.',
      'PLACEHOLDER: What do you usually do during recess?',
    ],
  ),
];

const part2Cards = [
  Part2Card(
    topic: 'PLACEHOLDER: Describe a place you like to visit.',
    prompts: [
      'where it is',
      'how often you go there',
      'what you do there',
      'and explain why you like it',
    ],
  ),
  Part2Card(
    topic: 'PLACEHOLDER: Describe a hobby you enjoy.',
    prompts: [
      'what the hobby is',
      'when you started it',
      'how you do it',
      'and explain why you enjoy it',
    ],
  ),
  Part2Card(
    topic: 'PLACEHOLDER: Describe a memorable school event.',
    prompts: [
      'what the event was',
      'when it happened',
      'who took part',
      'and explain why it was memorable',
    ],
  ),
];

const part3Tasks = [
  Part3Task(
    situation:
        'PLACEHOLDER: Your school is planning a new facility for students. '
        'Discuss with your partner which one the school should build.',
    options: [
      'PLACEHOLDER: reading room',
      'PLACEHOLDER: futsal court',
      'PLACEHOLDER: art studio',
      'PLACEHOLDER: science lab',
      'PLACEHOLDER: computer room',
      'PLACEHOLDER: garden',
    ],
  ),
  Part3Task(
    situation:
        'PLACEHOLDER: Your class wants to organise a fundraising activity. '
        'Discuss with your partner which activity to run.',
    options: [
      'PLACEHOLDER: food sale',
      'PLACEHOLDER: concert',
      'PLACEHOLDER: sports carnival',
      'PLACEHOLDER: book fair',
      'PLACEHOLDER: craft bazaar',
      'PLACEHOLDER: recycling drive',
    ],
  ),
  Part3Task(
    situation:
        'PLACEHOLDER: Your school is choosing a new club to offer students. '
        'Discuss with your partner which club would benefit students most.',
    options: [
      'PLACEHOLDER: debate club',
      'PLACEHOLDER: robotics club',
      'PLACEHOLDER: photography club',
      'PLACEHOLDER: cooking club',
      'PLACEHOLDER: gardening club',
      'PLACEHOLDER: drama club',
    ],
  ),
];
