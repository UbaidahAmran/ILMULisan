// SPM 1119/3 official band descriptors. PLACEHOLDER text to be replaced with
// the pasted official wording; the structure (bands 0-6, criteria, and which
// criteria belong to which marker) is final.

// Encik Hafiz's criteria: analytic bands 0-6.
export const ASSESSOR_CRITERIA = ['grammar', 'vocabulary', 'communicativeCompetence'];

// Puan Rohana's criterion: overall band 0-6.
export const INTERLOCUTOR_CRITERION = 'overall';

// Band descriptors: {band: text}. Placeholder wording pending the official
// descriptors; the band numbers and their order are fixed.
export const BANDS = {
  0: 'PLACEHOLDER: Did not demonstrate any measurable performance.',
  1: 'PLACEHOLDER: Very limited command of spoken English; largely incomprehensible.',
  2: 'PLACEHOLDER: Limited command; frequent breakdowns in communication.',
  3: 'PLACEHOLDER: Modest command; generally comprehensible with lapses.',
  4: 'PLACEHOLDER: Adequate command; generally effective despite inaccuracies.',
  5: 'PLACEHOLDER: Good command; effective and mostly accurate.',
  6: 'PLACEHOLDER: Excellent command; precise, fluent and effective.',
};

// Per-criterion descriptor sets. PLACEHOLDER pending official wording.
export const CRITERIA_DESCRIPTORS = {
  grammar: {
    title: 'Grammar',
    bands: {
      0: 'PLACEHOLDER: No observable grammatical control.',
      1: 'PLACEHOLDER: Isolated words/fragments; no grammatical control.',
      2: 'PLACEHOLDER: Basic structures only; frequent errors impede meaning.',
      3: 'PLACEHOLDER: Simple structures with some control; errors frequent.',
      4: 'PLACEHOLDER: Simple and some complex structures; errors do not impede.',
      5: 'PLACEHOLDER: Good range including complex structures; minor errors.',
      6: 'PLACEHOLDER: Wide range of complex structures; consistently accurate.',
    },
  },
  vocabulary: {
    title: 'Vocabulary',
    bands: {
      0: 'PLACEHOLDER: No observable vocabulary.',
      1: 'PLACEHOLDER: Isolated words only.',
      2: 'PLACEHOLDER: Very limited vocabulary; repetition and strain.',
      3: 'PLACEHOLDER: Sufficient for basic exchanges on familiar topics.',
      4: 'PLACEHOLDER: Reasonable range for familiar topics; some imprecision.',
      5: 'PLACEHOLDER: Good range; some flexibility and precision.',
      6: 'PLACEHOLDER: Wide range used flexibly and precisely.',
    },
  },
  communicativeCompetence: {
    title: 'Communicative Competence',
    bands: {
      0: 'PLACEHOLDER: Did not communicate.',
      1: 'PLACEHOLDER: Rarely responds; communication usually breaks down.',
      2: 'PLACEHOLDER: Responds with effort; needs prompting throughout.',
      3: 'PLACEHOLDER: Maintains simple exchanges; some prompting needed.',
      4: 'PLACEHOLDER: Maintains exchanges on familiar topics; fair turn-taking.',
      5: 'PLACEHOLDER: Initiates and responds well; good interaction.',
      6: 'PLACEHOLDER: Initiates, develops and concludes with ease.',
    },
  },
  overall: {
    title: 'Overall Spoken Performance',
    bands: {
      0: 'PLACEHOLDER: No performance to assess.',
      1: 'PLACEHOLDER: Very limited performance.',
      2: 'PLACEHOLDER: Limited performance.',
      3: 'PLACEHOLDER: Modest performance.',
      4: 'PLACEHOLDER: Adequate performance.',
      5: 'PLACEHOLDER: Good performance.',
      6: 'PLACEHOLDER: Excellent performance.',
    },
  },
};
