/** Both people in a 1:1 chat get the same id, whoever sends first. */
export function conversationIdFor(userIdA: string, userIdB: string) {
  return [userIdA, userIdB].sort().join("_");
}
