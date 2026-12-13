import js from "@eslint/js";
import { defineConfig } from "eslint/config";
import angular from "angular-eslint";
import ts from "typescript-eslint";

export default defineConfig(
  { ignores: ["src/environments/environment.ts"] },
  {
    files: ["src/**/*.ts"],
    extends: [
      js.configs.recommended,
      ts.configs.recommended,
      angular.configs.tsRecommended,
    ],
  },
  {
    files: ["src/**/*.html"],
    extends: [angular.configs.templateRecommended],
  },
);
