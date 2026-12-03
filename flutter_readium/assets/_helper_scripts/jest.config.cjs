// The helpers' tests (Mundibook ADR 0179). jest, ts-jest and jsdom come from the workspace root.
const path = require('path');

module.exports = {
  rootDir: __dirname,
  testEnvironment: 'jsdom',
  testMatch: ['<rootDir>/src/**/*.test.ts'],
  transform: {
    '^.+\\.ts$': ['ts-jest', { tsconfig: path.resolve(__dirname, 'tsconfig.test.json') }],
  },
};
