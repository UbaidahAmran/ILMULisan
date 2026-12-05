// Placeholder: Prompt 3 fills this in with real examiner/partner prompts.
// The contract: turnMessages(role, part, context, history) returns an array
// of {role, content} chat messages for ILMU_CHAT_FAST.

export function turnMessages(role, part, context, history) {
  return [
    {
      role: 'system',
      content: `[placeholder] You are the ${role} in SPM 1119/3 Part ${part}. Stay in role.`,
    },
    {
      role: 'user',
      content: `[placeholder] context: ${JSON.stringify(context ?? {})}; history: ${history?.length ?? 0} lines`,
    },
  ];
}
