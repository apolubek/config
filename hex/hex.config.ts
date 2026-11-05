import { defineHexConfig } from "@hex/commands"

const FILLER = /([.!?]\s+)?(,\s*)?(?<![\w'-])(?:u+h*m+|u+h+|e+r+m*|h+m+|m{2,})(?:\s*,|\.{3}|…)?(?![\w'-])/gi
const SENTENCE_START = "\u0000"

const removeFillers = (text: string) =>
  text
    .replace(FILLER, (_match, end: string | undefined, _comma, offset: number) =>
      end === undefined && offset > 0 ? " " : (end ?? "") + SENTENCE_START,
    )
    .replace(/\u0000[\s,]*(\p{Ll})/gu, (_match, letter: string) => letter.toUpperCase())
    .replace(/\u0000/g, "")
    .replace(/[ \t]{2,}/g, " ")
    .replace(/[ \t]+([,.!?;:])/g, "$1")
    .replace(/([.!?])(?:\s*[.,])+/g, "$1")
    .replace(/^[\s,.;:]+/, "")
    .trim()

export default defineHexConfig({
  transformations: {
    "remove-fillers": {
      name: "Remove fillers",
      description: "Drop hesitation sounds like um, uh, uhm, erm, hmm",
      transform: removeFillers,
    },
  },
})
