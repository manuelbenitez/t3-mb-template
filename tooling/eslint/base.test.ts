import assert from "node:assert/strict";
import { describe, it } from "node:test";
import { ESLint } from "eslint";
import config from "./base.ts";

const eslint = new ESLint({
  cwd: import.meta.dirname,
  overrideConfigFile: true,
  overrideConfig: config,
  fix: true,
});

async function lint(filePath: string, code: string) {
  const [result] = await eslint.lintText(code, { filePath });
  const jsdoc = result.messages.filter((m) => m.ruleId?.startsWith("jsdoc/"));
  return { jsdoc, output: result.output ?? code };
}

describe("jsdoc rules", () => {
  it("require JSDoc on every module-level declaration, not on locals or constructors", async () => {
    const { jsdoc } = await lint(
      "src/shapes.ts",
      [
        "export function exported() {",
        "  function nested() {}",
        "  return nested;",
        "}",
        "const local = 1;",
        "export class Service {",
        "  constructor() {}",
        "  run() {}",
        "  handler = () => 1;",
        "}",
        "export interface Shape { a: string }",
        "export type Alias = string;",
        "export enum Kind { A }",
        "export default () => local;",
        "export const exportedConst = 1;",
        "export abstract class Base {",
        "  abstract go(): void;",
        "}",
        "",
      ].join("\n"),
    );
    const lines = jsdoc
      .filter((m) => m.ruleId === "jsdoc/require-jsdoc")
      .map((m) => m.line);
    assert.deepEqual(lines, [1, 5, 6, 8, 9, 11, 12, 13, 14, 15, 16, 17]);
  });

  it("require JSDoc on bare and default-exported declarations", async () => {
    const { jsdoc } = await lint(
      "src/bare.tsx",
      [
        "function helper() {}",
        "class Store {}",
        "interface Props { a: string }",
        "type Id = string;",
        "enum Mode { A }",
        "export default function Page() {",
        "  return helper;",
        "}",
        "",
      ].join("\n"),
    );
    const lines = jsdoc
      .filter((m) => m.ruleId === "jsdoc/require-jsdoc")
      .map((m) => m.line);
    assert.deepEqual(lines, [1, 2, 3, 4, 5, 6]);
  });

  it("accept a documented exported const", async () => {
    const { jsdoc } = await lint(
      "src/const.ts",
      ["/** The retry limit. */", "export const retries = 3;", ""].join("\n"),
    );
    assert.deepEqual(jsdoc, []);
  });

  it("accept one block above an overload set", async () => {
    const { jsdoc } = await lint(
      "src/overload.ts",
      [
        "/**",
        " * Parses a value.",
        " *",
        " * @param value - The value.",
        " * @returns The number.",
        " */",
        "export function parse(value: string): number;",
        "export function parse(value: number): number;",
        "export function parse(value: string | number) {",
        "  return Number(value);",
        "}",
        "",
      ].join("\n"),
    );
    assert.deepEqual(jsdoc, []);
  });

  it("check an overload block's tags against the first signature", async () => {
    const block = (name: string) => [
      "/**",
      " * Parses a value.",
      " *",
      ` * @param ${name} - The value.`,
      " * @returns The number.",
      " */",
      "export function parse(text: string): number;",
      "export function parse(count: number): number;",
      "export function parse(input: string | number) {",
      "  return Number(input);",
      "}",
      "",
    ];
    const first = await lint("src/overload.ts", block("text").join("\n"));
    assert.deepEqual(first.jsdoc, []);
    const implementation = await lint(
      "src/overload.ts",
      block("input").join("\n"),
    );
    assert.deepEqual(implementation.jsdoc.map((m) => m.ruleId).sort(), [
      "jsdoc/check-param-names",
      "jsdoc/require-param",
    ]);
  });

  it("accept an overload block above the widest signature, not above a narrower one", async () => {
    const block = [
      "/**",
      " * Pads a value.",
      " *",
      " * @param text - The value.",
      " * @param width - The width.",
      " * @returns The padded text.",
      " */",
    ];
    const tail = [
      "export function pad(text: string, width = 8) {",
      "  return text.padStart(width);",
      "}",
      "",
    ];
    const widest = [
      "export function pad(text: string, width: number): string;",
      "export function pad(text: string): string;",
    ];
    const first = await lint(
      "src/overload.ts",
      [...block, ...widest, ...tail].join("\n"),
    );
    assert.deepEqual(first.jsdoc, []);
    const narrower = await lint(
      "src/overload.ts",
      [...block, ...widest.toReversed(), ...tail].join("\n"),
    );
    assert.deepEqual(
      narrower.jsdoc.map((m) => m.ruleId),
      ["jsdoc/check-param-names"],
    );
  });

  it("require a block on a class-method overload set, but not its tags", async () => {
    const overloads = [
      "  parse(input: string): number;",
      "  parse(input: number): number;",
      "  parse(value: string | number): number {",
      '    if (value === "") throw new Error("empty");',
      "    return Number(value);",
      "  }",
      "}",
      "",
    ];
    const head = ["/**", " * Parses values.", " */", "export class Parser {"];
    const bare = await lint(
      "src/parser.ts",
      [...head, ...overloads].join("\n"),
    );
    assert.deepEqual(
      bare.jsdoc.map((m) => [m.line, m.ruleId]),
      [5, 6, 7].map((line) => [line, "jsdoc/require-jsdoc"]),
    );
    const summaryOnly = await lint(
      "src/parser.ts",
      [...head, "  /** Parses one value. */", ...overloads].join("\n"),
    );
    assert.deepEqual(summaryOnly.jsdoc, []);
  });

  it("require a second block on an export-default overload implementation", async () => {
    const { jsdoc } = await lint(
      "src/overload.ts",
      [
        "/**",
        " * Parses a value.",
        " *",
        " * @param value - The value.",
        " */",
        "export default function parse(value: string): void;",
        "export default function parse(value: unknown) {",
        "  void value;",
        "}",
        "",
      ].join("\n"),
    );
    assert.deepEqual(
      jsdoc
        .filter((m) => m.ruleId === "jsdoc/require-jsdoc")
        .map((m) => m.line),
      [7],
    );
  });

  it("require JSDoc on the methods of a class inside a function", async () => {
    const { jsdoc } = await lint(
      "src/factory.ts",
      [
        "/**",
        " * Makes the class.",
        " *",
        " * @returns The class.",
        " */",
        "export function make() {",
        "  return class {",
        "    run() {}",
        "  };",
        "}",
        "",
      ].join("\n"),
    );
    assert.deepEqual(
      jsdoc
        .filter((m) => m.ruleId === "jsdoc/require-jsdoc")
        .map((m) => m.line),
      [8],
    );
  });

  it("accept a JSX pragma docblock", async () => {
    const { jsdoc } = await lint(
      "src/styled.tsx",
      [
        "/** @jsxImportSource @emotion/react */",
        'import { css } from "@emotion/react";',
        "",
        "/** The card styles. */",
        "export const card = css;",
        "",
      ].join("\n"),
    );
    assert.deepEqual(jsdoc, []);
  });

  it("reject a JSX pragma docblock as a declaration's JSDoc", async () => {
    const { jsdoc } = await lint(
      "src/pragma.tsx",
      [
        "/** @jsxRuntime automatic */",
        "export const foo = 1;",
        "",
        "/** @jsxImportSource preact */",
        "interface Props { a: string }",
        "",
        "/** @jsx h */",
        "function render() {}",
        "",
        "/** @jsxFrag Fragment */",
        "export default class Page {}",
        "",
      ].join("\n"),
    );
    assert.deepEqual(
      jsdoc.map((m) => [m.line, m.ruleId]),
      [1, 4, 7, 10].map((line) => [line, "jsdoc/no-restricted-syntax"]),
    );
  });

  it("reject a JSX pragma docblock on every other declaration form", async () => {
    const { jsdoc } = await lint(
      "src/pragma.tsx",
      [
        "/** The store. */",
        "export abstract class Store {",
        "  /** @jsx h */",
        "  run() {}",
        "  /** @jsx h */",
        "  handler = () => 1;",
        "  /** @jsx h */",
        "  abstract go(): void;",
        "}",
        "/** @jsx h */",
        "export type Id = string;",
        "/** @jsx h */",
        "enum Mode { A }",
        "/** @jsx h */",
        "const local = 1;",
        "/** @jsx h */",
        "export function reset(): void;",
        "export function reset(): void {}",
        "/** @jsx h */",
        "export default () => local;",
        "",
      ].join("\n"),
    );
    assert.deepEqual(
      jsdoc
        .filter((m) => m.ruleId === "jsdoc/no-restricted-syntax")
        .map((m) => m.line),
      [3, 5, 7, 10, 12, 14, 16, 19],
    );
  });

  it("accept a JSX pragma docblock a blank line above a declaration", async () => {
    const { jsdoc } = await lint(
      "src/pragma.tsx",
      [
        "/** @jsxImportSource preact */",
        "",
        "/** The card. */",
        "export const card = 1;",
        "",
      ].join("\n"),
    );
    assert.deepEqual(jsdoc, []);
  });

  it("reject a test-environment docblock as a declaration's JSDoc", async () => {
    const { jsdoc } = await lint(
      "src/env.ts",
      [
        "/** @vitest-environment node */",
        "export const foo = 1;",
        "",
        "/** @jest-environment jsdom */",
        "export type Id = string;",
        "",
        "/** @vitest-environment node */",
        "export function twice(n: number) {",
        "  return n * 2;",
        "}",
        "",
      ].join("\n"),
    );
    assert.deepEqual(
      jsdoc.map((m) => [m.line, m.ruleId]),
      [1, 4, 7].map((line) => [line, "jsdoc/no-restricted-syntax"]),
    );
  });

  it("accept a pragma on a declaration in a test file, which needs no JSDoc", async () => {
    const { jsdoc } = await lint(
      "src/a.test.mts",
      [
        "/** @vitest-environment jsdom */",
        "const helper = 1;",
        "",
        "/** @jest-environment node */",
        "function make(n: number) {",
        '  if (n < 0) throw new Error("negative");',
        "  return n;",
        "}",
        "",
      ].join("\n"),
    );
    assert.deepEqual(jsdoc, []);
  });

  it("reject @inheritdoc on a declaration that inherits nothing", async () => {
    const { jsdoc } = await lint(
      "src/inherit.ts",
      [
        "/** @inheritdoc */",
        "export function run(n: number) {",
        "  return n;",
        "}",
        "",
        "/** @inheritdoc */",
        "export const limit = 1;",
        "",
        "/**",
        " * A base task.",
        " */",
        "export class Task {",
        "  /** @inheritdoc */",
        "  toString() {",
        '    return "task";',
        "  }",
        "}",
        "",
      ].join("\n"),
    );
    assert.deepEqual(
      jsdoc.map((m) => [m.line, m.ruleId]),
      [1, 6].map((line) => [line, "jsdoc/no-restricted-syntax"]),
    );
  });

  for (const file of ["src/a.mts", "src/a.cts"]) {
    it(`require JSDoc in ${file}`, async () => {
      const { jsdoc } = await lint(file, "export const a = 1;\n");
      assert.deepEqual(
        jsdoc.map((m) => [m.line, m.ruleId]),
        [[1, "jsdoc/require-jsdoc"]],
      );
    });
  }

  it("accept a complete block", async () => {
    const { jsdoc } = await lint(
      "src/login.ts",
      [
        "/**",
        " * Checks the password.",
        " *",
        " * @param password - The password.",
        " * @returns Whether it matches.",
        " * @throws {Error} When the password is empty.",
        " */",
        "export function check(password: string) {",
        '  if (!password) throw new Error("empty");',
        '  return password === "x";',
        "}",
        "",
      ].join("\n"),
    );
    assert.deepEqual(jsdoc, []);
  });

  it("never delete text on --fix", async () => {
    const { output } = await lint(
      "src/keep.ts",
      [
        "/**",
        " * Keeps a value.",
        " *",
        " * Steps:",
        " * * parse the token",
        " * * check the role",
        " *",
        " * @internal Kept for the migration.",
        " * @abstract",
        " * @typeParam T - The value type.",
        " * @param value - The value.",
        " * @param [count=1] - How many.",
        " * @returns The value.",
        " */",
        "export function keep<T>(value: T, count = 1): T {",
        "  return count ? value : value;",
        "}",
        "",
      ].join("\n"),
    );
    assert.match(output, /@internal Kept for the migration\./);
    // An alias tag is renamed to its canonical name (`@typeParam` to
    // `@template`); its text must survive.
    assert.match(output, / T - The value type\./);
    assert.match(output, /\[count=1\]/);
    assert.match(output, / \* \* parse the token\n \* \* check the role/);
    assert.match(output, /@abstract/);
  });

  it("rewrite a {type}, the hyphen and the blank line on --fix, keeping the text", async () => {
    const { output } = await lint(
      "src/echo.ts",
      [
        "/**",
        " * Echoes a value.",
        " * @param {string} value The value.",
        " * @returns {string} The same value.",
        " */",
        "export function echo(value: string): string {",
        "  return value;",
        "}",
        "",
      ].join("\n"),
    );
    assert.match(
      output,
      / \* Echoes a value\.\n \*\n \* @param value - The value\.\n \* @returns The same value\.\n/,
    );
  });

  it("never insert placeholder tags on --fix", async () => {
    const code = [
      "/** Echoes the value. */",
      "export function echo(value: string): string {",
      "  return value;",
      "}",
      "",
    ].join("\n");
    const { output } = await lint("src/echo.ts", code);
    assert.equal(output, code);

    const typedef = await lint(
      "src/foo.ts",
      "/**\n * Shape.\n *\n * @typedef {object} Foo\n */\nexport type Foo = { a: string };\n",
    );
    assert.doesNotMatch(typedef.output, /@property/);
  });

  for (const file of ["src/a.ts", "src/config/jwt.config.ts"]) {
    it(`require JSDoc in ${file}`, async () => {
      const { jsdoc } = await lint(file, "export const a = 1;\n");
      assert.deepEqual(
        jsdoc.map((m) => m.ruleId),
        ["jsdoc/require-jsdoc"],
      );
    });
  }

  it("leave plain JavaScript and its {types} alone", async () => {
    const { jsdoc, output } = await lint(
      "scripts/check.mjs",
      [
        "/**",
        " * @param {number} a",
        " * @returns {number}",
        " */",
        "export function f(a) {",
        "  return a;",
        "}",
        "export const g = 1;",
        "",
      ].join("\n"),
    );
    assert.deepEqual(jsdoc, []);
    assert.match(output, /@param \{number\} a/);
  });

  for (const tag of ["vitest-environment", "jest-environment"]) {
    it(`accept a @${tag} docblock`, async () => {
      const { jsdoc } = await lint(
        "src/widget.ts",
        `/** @${tag} jsdom */\nimport "./setup";\n`,
      );
      assert.deepEqual(jsdoc, []);
    });
  }

  it("treat a tag that only starts like a pragma as an unknown tag", async () => {
    const { jsdoc } = await lint(
      "src/widget.ts",
      "/** @jest-environment-options */\nexport const a = 1;\n",
    );
    assert.ok(jsdoc.some((m) => m.ruleId === "jsdoc/check-tag-names"));
    assert.ok(!jsdoc.some((m) => m.ruleId === "jsdoc/no-restricted-syntax"));
  });

  for (const file of [
    "src/a.spec.ts",
    "src/a.spec.tsx",
    "src/a.spec.cts",
    "src/a.e2e-spec.ts",
    "src/a.e2e-spec.mts",
    "src/a.test.ts",
    "src/a.test.tsx",
    "src/a.test.mts",
    "src/a.stories.tsx",
    "vite.config.mts",
    "src/testing/a.ts",
  ]) {
    it(`exempt ${file}`, async () => {
      const { jsdoc } = await lint(file, "export const a = 1;\n");
      assert.deepEqual(jsdoc, []);
    });
  }
});
