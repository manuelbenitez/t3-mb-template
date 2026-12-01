import importPlugin from "eslint-plugin-import";
import jsdoc from "eslint-plugin-jsdoc";
import react from "eslint-plugin-react";
import reactHooks from "eslint-plugin-react-hooks";
import tseslint from "typescript-eslint";
import { fixupPluginRules } from "@eslint/compat";
import js from "@eslint/js";

/** The files the JSDoc rules apply to: they assume types live in TypeScript. */
const typescript = ["**/*.ts", "**/*.tsx", "**/*.mts", "**/*.cts"];

/**
 * Selectors for a declaration at the top of a module, bare or exported.
 *
 * @param node - The AST node type.
 * @returns One selector per form.
 */
const moduleLevel = (node: string) => [
  `Program > ${node}`,
  `Program > ExportNamedDeclaration > ${node}`,
  `Program > ExportDefaultDeclaration > ${node}`,
];

/** Docblock pragmas a tool reads from the top of a file; they carry no summary. */
const pragmaTags = [
  "vitest-environment",
  "jest-environment",
  "jsx",
  "jsxFrag",
  "jsxImportSource",
  "jsxRuntime",
];

/** Tags that exempt a block from its summary and its other tags. */
const docExempt = ["inheritdoc", ...pragmaTags];

/** The declaration nodes a JSDoc block attaches to outside a class body. */
const declarations = [
  'ExportNamedDeclaration[declaration.type="VariableDeclaration"]',
  'ExportDefaultDeclaration[declaration.type="ArrowFunctionExpression"]',
  "VariableDeclaration",
  "FunctionDeclaration",
  "TSDeclareFunction",
  "ClassDeclaration",
  "TSInterfaceDeclaration",
  "TSTypeAliasDeclaration",
  "TSEnumDeclaration",
];

export default tseslint.config(
  {
    ignores: [
      "*.config.js",
      "*.config.ts",
      "dist/**",
      "node_modules/**",
      ".next/**",
      "coverage/**",
    ],
  },
  js.configs.recommended,
  ...tseslint.configs.recommended,
  {
    // react and import predate ESLint 10's context API; the compat shim
    // restores it. Drop the wrapper once they declare eslint ^10.
    plugins: {
      react: fixupPluginRules(react),
      "react-hooks": reactHooks,
      import: fixupPluginRules(importPlugin),
    },
    settings: {
      react: { version: "detect" },
    },
    rules: {
      ...react.configs.recommended.rules,
      ...reactHooks.configs.recommended.rules,
      "react/react-in-jsx-scope": "off",
      "import/no-duplicates": "error",
      "react/self-closing-comp": "error",
    },
  },
  // The convention: internal-docs/conventions/code-style.md. Fixers that would
  // insert placeholder docs or delete text stay off: the on-edit hook runs
  // --fix unseen. TypeScript files only, since the rules assume no `{types}`.
  {
    files: typescript,
    plugins: { jsdoc },
    rules: {
      ...jsdoc.configs["flat/recommended-typescript-error"].rules,
      "jsdoc/require-jsdoc": [
        "error",
        {
          publicOnly: false,
          require: { FunctionDeclaration: false },
          enableFixer: false,
          contexts: [
            ...moduleLevel("FunctionDeclaration"),
            // The plugin does not look past `export` for a variable, so the
            // exported form is matched on the export node itself.
            "Program > VariableDeclaration",
            'Program > ExportNamedDeclaration[declaration.type="VariableDeclaration"]',
            ...moduleLevel("ClassDeclaration"),
            ...moduleLevel("TSInterfaceDeclaration"),
            ...moduleLevel("TSTypeAliasDeclaration"),
            ...moduleLevel("TSEnumDeclaration"),
            "Program > ExportDefaultDeclaration > ArrowFunctionExpression",
            'MethodDefinition:not([kind="constructor"])',
            "TSAbstractMethodDefinition",
            'PropertyDefinition[value.type="ArrowFunctionExpression"]',
          ],
        },
      ],
      "jsdoc/require-description": [
        "error",
        {
          contexts: ["any"],
          exemptedBy: docExempt,
        },
      ],
      // A pragma block is exempt from a summary only apart from a declaration;
      // directly on a declaration it would stand in for the JSDoc, and so would
      // an @inheritdoc with no member to inherit from. This rule matches nothing
      // for a selector with a combinator, so one plain entry per node; the
      // export forms are the ones the inner node does not see.
      "jsdoc/no-restricted-syntax": [
        "error",
        {
          contexts: [
            ...[
              ...declarations,
              "MethodDefinition",
              "TSAbstractMethodDefinition",
              "PropertyDefinition",
            ].map((context) => ({
              context,
              comment: `JsdocBlock:has(JsdocTag[tag=/^(${pragmaTags.join("|")})$/])`,
              message:
                "A pragma (@jsx..., @vitest-environment, @jest-environment) is not JSDoc: put it first in the file, a blank line above the code, and give this its own JSDoc.",
            })),
            ...declarations.map((context) => ({
              context,
              comment: 'JsdocBlock:has(JsdocTag[tag="inheritdoc"])',
              message:
                "@inheritdoc copies the docs of a class member it overrides; outside a class there is nothing to inherit, so document this here.",
            })),
          ],
        },
      ],
      "jsdoc/check-tag-names": [
        "error",
        {
          typed: true,
          jsxTags: true,
          enableFixer: false,
          definedTags: ["vitest-environment", "jest-environment"],
        },
      ],
      "jsdoc/empty-tags": "off",
      "jsdoc/no-defaults": "off",
      "jsdoc/require-property": "off",
      "jsdoc/no-multi-asterisks": ["error", { allowWhitespace: true }],
      // A pragma block in a test file attaches to the next declaration, which
      // needs no JSDoc there; elsewhere no-restricted-syntax rejects it.
      "jsdoc/require-param": [
        "error",
        {
          enableFixer: false,
          checkDestructured: false,
          unnamedRootBase: ["props", "arg"],
          exemptedBy: docExempt,
        },
      ],
      "jsdoc/check-param-names": ["error", { checkDestructured: false }],
      "jsdoc/require-returns": [
        "error",
        { enableFixer: false, exemptedBy: docExempt },
      ],
      "jsdoc/require-throws": ["error", { exemptedBy: docExempt }],
      "jsdoc/require-throws-description": "error",
      "jsdoc/require-hyphen-before-param-description": "error",
      "jsdoc/no-blank-blocks": "error",
      "jsdoc/tag-lines": ["error", "any", { startLines: 1 }],
    },
  },
  {
    files: [
      "**/*.spec.{ts,tsx,mts,cts}",
      "**/*.e2e-spec.{ts,tsx,mts,cts}",
      "**/*.test.{ts,tsx,mts,cts}",
      "**/*.stories.tsx",
      "*.config.{mts,cts}",
      "**/testing/**",
    ],
    // No JSDoc is required here, so a pragma has nothing to stand in for.
    rules: {
      "jsdoc/require-jsdoc": "off",
      "jsdoc/no-restricted-syntax": "off",
    },
  },
);
