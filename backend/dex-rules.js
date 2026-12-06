// Director Dex's deterministic decision rules, extracted so they can be
// unit-tested. Order matters: secondsLeft first (never break the clock),
// then the follow-up budget (a student who keeps answering briefly must
// not be asked for more on every answer), then the short-answer rule.
// Returns null when no rule applies — the AI makes the hard call.

export function dexRuleDecision({ secondsLeft, followUpsUsed, wordCount }) {
  if (secondsLeft < 15) {
    return {
      action: 'move_on',
      reason: `seconds left (${Math.round(secondsLeft)}) below 15`,
      source: 'rule',
    };
  }
  if (followUpsUsed >= 1) {
    return {
      action: 'move_on',
      reason: 'one follow-up already used on this question',
      source: 'rule',
    };
  }
  if (wordCount < 8) {
    return {
      action: 'ask_more',
      reason: `answer only ${wordCount} words (<8)`,
      source: 'rule',
    };
  }
  return null;
}
