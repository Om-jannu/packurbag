/** Drops the query string from a request log line. Query strings carry
 * personal data, such as the city in /weather?city=… and the coordinates
 * sent to the weather and nearby routes, and every log line ends up in
 * Render's logs. The path and status are enough for debugging. */
export function withoutQueryString(line: string): string {
  return line.replace(/\?\S*/g, "");
}
