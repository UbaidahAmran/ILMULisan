// Summarised from the SPM 1119/3 assessment scales published with SPM trial
// papers; check against the official Lembaga Peperiksaan wording. Practice
// estimate only.

// Encik Hafiz's criteria: analytic scales, bands 0-6.
// Bands 2 and 4 have no separate descriptor: they share features of the
// bands on either side. Band 0: below band 1, not enough language to
// assess, or uses a language other than English.
export const ASSESSOR_CRITERIA = ['grammar', 'vocabulary', 'communicativeCompetence'];

// Puan Rohana's criterion: global scale, bands 0-6.
export const INTERLOCUTOR_CRITERION = 'overall';

export const BANDS_NOTE =
  'Bands 2 and 4 share features of the bands on either side. ' +
  'Band 0: below band 1, not enough language to assess, or uses a language other than English.';

export const CRITERIA_DESCRIPTORS = {
  grammar: {
    title: 'Grammar',
    bands: {
      0: 'Below band 1: not enough language to assess, or uses a language other than English.',
      1: 'Sufficient control of simple grammatical structures.',
      2: 'Shares features of the bands on either side (1 and 3).',
      3: 'Good control of simple structures; attempts some complex structures, with errors.',
      4: 'Shares features of the bands on either side (3 and 5).',
      5: 'Good degree of accuracy; good control of simple structures and some complex structures.',
      6: 'Consistently maintains a high degree of grammatical accuracy, including complex structures.',
    },
  },
  vocabulary: {
    title: 'Vocabulary',
    bands: {
      0: 'Below band 1: not enough language to assess, or uses a language other than English.',
      1: 'Sufficient vocabulary to talk about everyday situations and familiar topics.',
      2: 'Shares features of the bands on either side (1 and 3).',
      3: 'Appropriate vocabulary for everyday situations and familiar topics; some errors.',
      4: 'Shares features of the bands on either side (3 and 5).',
      5: 'Wide range of appropriate vocabulary on familiar topics.',
      6: 'Wide range of appropriate vocabulary, including on abstract, complex and unfamiliar topics.',
    },
  },
  communicativeCompetence: {
    title: 'Communicative Competence',
    bands: {
      0: 'Below band 1: not enough language to assess, or uses a language other than English.',
      1: 'Makes self understood, but with pauses and false starts.',
      2: 'Shares features of the bands on either side (1 and 3).',
      3: 'Expresses self clearly with some hesitation; maintains simple interaction; asks for clarification when needed.',
      4: 'Shares features of the bands on either side (3 and 5).',
      5: 'Expresses self with little hesitation; develops the interaction and negotiates towards an outcome.',
      6: 'Initiates, maintains, develops and closes a conversation with ease.',
    },
  },
  overall: {
    title: 'Overall Spoken Performance (given by the interlocutor)',
    bands: {
      0: 'Does not produce enough language to be assessed.',
      1: 'Needs prompting and support; gives basic information on familiar topics using short phrases.',
      2: 'Shares features of the bands on either side (1 and 3).',
      3: 'Needs some prompting and support; maintains interaction on familiar matters in a simple, direct way.',
      4: 'Shares features of the bands on either side (3 and 5).',
      5: 'Needs very little prompting and support; gives longer responses on familiar matters despite some hesitation.',
      6: 'Produces extended, relevant stretches of language with very little prompting or support; maintains and develops the interaction; works around gaps in grammar or vocabulary.',
    },
  },
};
