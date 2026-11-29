import js from '@eslint/js';
import globals from 'globals';
import reactHooks from 'eslint-plugin-react-hooks';
import reactRefresh from 'eslint-plugin-react-refresh';
import tseslint from 'typescript-eslint';

export default tseslint.config(
  { ignores: ['dist', 'dist-fixtures', 'playwright-report', 'test-results', 'scripts'] },
  {
    files: ['**/*.{ts,tsx}'],
    extends: [js.configs.recommended, ...tseslint.configs.strictTypeChecked],
    languageOptions: {
      ecmaVersion: 2022,
      globals: globals.browser,
      parserOptions: { projectService: true, tsconfigRootDir: import.meta.dirname },
    },
    plugins: { 'react-hooks': reactHooks, 'react-refresh': reactRefresh },
    rules: {
      ...reactHooks.configs.recommended.rules,
      'react-refresh/only-export-components': ['warn', { allowConstantExport: true }],
      '@typescript-eslint/restrict-template-expressions': ['error', { allowNumber: true }],
      'no-restricted-imports': [
        'error',
        {
          paths: [
            { name: '@supabase/supabase-js', message: 'Only src/local-supabase (Step 01B, development-only) may use the Supabase SDK, behind repository interfaces.' },
          ],
        },
      ],
    },
  },
  {
    files: ['src/**/*.{ts,tsx}'],
    ignores: ['src/fixtures/**', 'src/local-supabase/**', 'src/app/bootstrap.ts', 'src/**/*.test.{ts,tsx}', 'src/test/**'],
    rules: {
      'no-restricted-imports': [
        'error',
        {
          paths: [{ name: '@supabase/supabase-js', message: 'Only src/local-supabase may use the Supabase SDK.' }],
          patterns: [
            { group: ['**/fixtures', '**/fixtures/**'], message: 'Only the bootstrap may import fixtures; use the repository interfaces.' },
            { group: ['**/local-supabase', '**/local-supabase/**'], message: 'Only the bootstrap may import the local Supabase adapter.' },
          ],
        },
      ],
    },
  },
  {
    // The development-only local adapter may use the SDK; it still may not import fixtures.
    files: ['src/local-supabase/**/*.{ts,tsx}'],
    rules: {
      'no-restricted-imports': ['error', { patterns: [{ group: ['**/fixtures', '**/fixtures/**'], message: 'The local adapter never falls back to fixtures.' }] }],
    },
  },
);
