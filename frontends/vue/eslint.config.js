import js from "@eslint/js";
import { defineConfig } from "eslint/config";
import vue from "eslint-plugin-vue";
import vueParser from "vue-eslint-parser";
import ts from "typescript-eslint";

export default defineConfig(
  ...vue.configs["flat/essential"],
  {
    files: ["src/**/*.{ts,vue}"],
    extends: [js.configs.recommended, ts.configs.recommended],
  },
  {
    files: ["src/**/*.vue"],
    languageOptions: {
      parser: vueParser,
      parserOptions: { parser: ts.parser },
    },
  },
);
