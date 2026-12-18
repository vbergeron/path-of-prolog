/// <reference types="vite/client" />

interface ImportMetaEnv {
  readonly VITE_PROLOG_REPO?: string;
  readonly VITE_PROLOG_REF?: string;
  readonly VITE_TREE_TAG?: string;
}

interface ImportMeta {
  readonly env: ImportMetaEnv;
}

declare module "swipl-wasm/dist/swipl/swipl-web.js" {
  import SWIPL from "swipl-wasm/dist/swipl/swipl-web";
  export default SWIPL;
}
