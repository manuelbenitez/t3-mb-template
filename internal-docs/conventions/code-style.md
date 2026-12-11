# Code style: JSDoc and comments

The code says what it does through its names and its shape. JSDoc says what a declaration is for and what it promises: the part a caller sees in the editor. Comments that walk through the code step by step don't belong.

## JSDoc on every module-level declaration

Every function, component, hook, class, class method (an arrow-function property counts), `const`, `type`, `interface` and `enum` declared at the top of a module carries a JSDoc block, exported or not. Locals inside a function body don't, with one exception the lint applies: the methods of a class declared inside a function (a factory or a mixin) still need one.

- A one-line summary of what it is for or what it guarantees, not a restatement of its name.
- `@param name - description` for every parameter, `@returns` when it returns a value, `@throws {Type}` for every exception it throws itself.
- ESLint checks `@throws` only where it can see the `throw`: a synchronous function. It skips async functions, where most NestJS exceptions are thrown, so there the tag is on the author and the review. The same goes for `@param` and `@returns` on an abstract method, and for every tag on an overloaded class method (one block above its first signature): the block is required, its tags are not checked. An overloaded function takes one block above its first signature (an `export default` overload set also needs one on its implementation, which the plugin cannot pair with the signatures). The lint checks that block's `@param` and `@returns` against the first signature, by its parameter names, and rejects one that only a later signature has, so put the widest signature first; a `throw` only the implementation has is on the author.
- No types in braces on `@param` or `@returns`: TypeScript already has them. `@throws` keeps its `{Type}`, since the signature can't say what a function throws.
- A destructured parameter is documented by its root (`@param props - ...` for a component); its fields aren't listed.
- A decorator or package name in prose goes in backticks (`` `@Public()` ``), or the parser reads it as a tag.

```ts
/**
 * Checks the email and password and signs a token.
 *
 * @param loginDto - Email and password.
 * @returns The access token and the public user.
 * @throws {UnauthorizedException} When the email is unknown or the password is wrong.
 */
async login(loginDto: LoginDto) {
```

Exempt: `*.spec`, `*.e2e-spec` and `*.test` files (`.ts`, `.tsx`, `.mts`, `.cts`), `*.stories.tsx`, `**/testing/**`, a package's root `*.config.*`, plain JavaScript files (the rules assume TypeScript, with no `{types}`), `packages/ui` (shadcn files, whose ESLint config doesn't extend the shared base) and `tooling/` (no ESLint config of its own; the convention still applies by hand).

## Comments inside the code

A `//` comment is for a why the code can't say: an ordering requirement, a constraint from outside, a workaround and when it can go. It never describes the next line.

```ts
// Bad: the call already says this.
// Global validation pipe
app.useGlobalPipes(new ValidationPipe({ whitelist: true }));

// Good: the order is not visible in the code.
// Order matters: authenticate first, then check roles.
{ provide: APP_GUARD, useClass: JwtAuthGuard },
```

Tool directives are not comments in this sense: `// eslint-disable-next-line`, `// @ts-expect-error`, `// @vitest-environment jsdom`, `// c8 ignore next`.

If a block needs a comment to be understood, extract it into a function whose name and JSDoc say it.

## What enforces it

- **ESLint** (`eslint-plugin-jsdoc`, configured in `tooling/eslint/base.ts`) for the JSDoc rules. The editor, the pre-commit hook (lefthook) and CI's `pnpm lint` all run it. Fixers that would insert placeholder docs or delete text (`require-param`, `require-returns`, `require-property`, `empty-tags`, `no-defaults`, the removal of tags TypeScript makes redundant, and the `no-multi-asterisks` strip of `* item` bullets) are off, so `--fix` never writes an empty block or drops a word of a description. It still rewrites a block in place: it strips a `{type}` from `@param` and `@returns` (TypeScript has it), adds the hyphen before a parameter description and the blank line before the tags, and renames an alias tag to its canonical name (`@typeParam` to `@template`). A pragma docblock (`/** @jsxImportSource ... */`, `/** @vitest-environment jsdom */`) belongs first in the file, before any code (a `"use client"` directive included) and apart from the first declaration: that is where TypeScript and the test runners look for it, and the lint does not check its position. Directly on a declaration it is an error, since it would stand in for that declaration's JSDoc; the exempt files above need none, so there it is allowed. The same goes for `@inheritdoc` outside a class body, where there is no member to inherit from. `tooling/eslint/base.test.ts` pins this; it runs in `pnpm test` and CI, and in `bash scripts/test-changed.sh` only for the app and package workspaces.
- **The on-edit hook** (`.claude/hooks/format-on-edit.sh`) passes the `jsdoc/*` errors left after its `eslint --fix` back to Claude right after the edit, notes when an edit adds `//` comments, and says so when eslint could not run or could not parse the file and the check was skipped. See [runbooks/local-gates.md](../runbooks/local-gates.md).
- The `//` rule itself is a convention, held by the on-edit note and by whoever reviews the PR; no lint rule can tell a why from a what.

## Bypass

For a TypeScript declaration that really needs none (rare: a generated file, a re-export shim), disable the rule on that line with a reason. Plain JavaScript needs no bypass: the rules don't run there, and a `jsdoc/*` directive in a `.js` file names a rule ESLint doesn't know.

```ts
// eslint-disable-next-line jsdoc/require-jsdoc -- generated by <tool>
```
