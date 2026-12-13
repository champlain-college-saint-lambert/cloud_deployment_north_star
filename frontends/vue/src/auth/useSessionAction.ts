import { ref } from "vue";

export function useSessionAction() {
  const pending = ref(false);
  const failed = ref(false);

  async function run(action: () => Promise<void>) {
    pending.value = true;
    failed.value = false;
    try {
      await action();
    } catch {
      failed.value = true;
    } finally {
      pending.value = false;
    }
  }

  return { pending, failed, run };
}
