import type { CSSProperties, ReactNode } from "react";

type Tone = "amber" | "white" | "coral" | "teal";
type Shape = "round" | "oval" | "label";

const tones: Record<Tone, string> = {
  amber: "bg-amber text-teal-dark border-teal-dark",
  white: "bg-white text-teal-dark border-teal",
  coral: "bg-teal-dark text-white border-coral",
  teal: "bg-teal text-white border-amber",
};

const shapes: Record<Shape, string> = {
  round: "h-[7.25rem] w-[7.25rem] rounded-full",
  oval: "h-[6rem] w-[9.5rem] rounded-[50%]",
  label: "min-h-[5.5rem] w-[9rem] rounded-2xl",
};

/**
 * A hotel-luggage label stuck on the case. The text is real content, so the
 * sticker is a list item; the tilt and slap-on motion are decoration.
 */
export default function Sticker({
  tone,
  shape,
  tilt,
  delay = 0,
  className = "",
  children,
}: {
  tone: Tone;
  shape: Shape;
  tilt: number;
  delay?: number;
  className?: string;
  children: ReactNode;
}) {
  const style = {
    "--tilt": `${tilt}deg`,
    transform: `rotate(${tilt}deg)`,
    animationDelay: `${delay}ms`,
    // inner ring, like the printed border on a hotel label
    outline: "2px solid currentColor",
    outlineOffset: "-8px",
  } as CSSProperties;
  return (
    <li
      style={style}
      className={`animate-slap flex flex-col items-center justify-center border-[3px] px-3 py-2 text-center shadow-[0_6px_14px_rgba(0,0,0,0.28)] ${tones[tone]} ${shapes[shape]} ${className}`}
    >
      {children}
    </li>
  );
}
