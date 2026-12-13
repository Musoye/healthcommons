import { ref } from 'vue'

export type ToastTone = 'info' | 'success' | 'warning' | 'error'

export interface ToastItem {
  id: number
  tone: ToastTone
  title: string
  message?: string
}

const toasts = ref<ToastItem[]>([])
let nextToastId = 1

export function useToast() {
  function dismissToast(id: number) {
    toasts.value = toasts.value.filter((item) => item.id !== id)
  }

  function pushToast(
    tone: ToastTone,
    title: string,
    message?: string,
    durationMs = 4500,
  ): number {
    const id = nextToastId++
    toasts.value = [...toasts.value, { id, tone, title, message }]

    if (durationMs > 0) {
      setTimeout(() => dismissToast(id), durationMs)
    }
    return id
  }

  return {
    toasts,
    pushToast,
    dismissToast,
    success: (title: string, message?: string) => pushToast('success', title, message),
    error: (title: string, message?: string) => pushToast('error', title, message, 6000),
    info: (title: string, message?: string) => pushToast('info', title, message),
    warning: (title: string, message?: string) => pushToast('warning', title, message, 5500),
  }
}
