---
name: consult-opus
description: Ask Opus one narrow, hard question (design trade-off, tricky bug hypothesis) and get an answer of at most 300 words.
context: fork
agent: opus-consultant
argument-hint: "<one narrow question, with file paths if relevant>"
---
Question: $ARGUMENTS

Answer only this question, in at most 300 words.
