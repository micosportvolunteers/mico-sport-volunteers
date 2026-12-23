// ============================================================================
// CONFIGURAZIONE CENTRALIZZATA — MiCo Sport Volunteers (v17)
// ============================================================================
// Compila questi parametri quando attivi i servizi ufficiali (Supabase / PayPal / WhatsApp).
// Finché restano vuoti, il portale funziona automaticamente in modalità locale/demo sicura.

window.MICO_CONFIG = {
  // 1. SUPABASE (Database & Autenticazione Console Amministrativa)
  // Trovi questi due valori nel pannello Supabase -> Project Settings -> API
  SUPABASE_URL: "",
  SUPABASE_ANON_KEY: "",

  // 2. DONAZIONI PAYPAL (Inserisci l'handle PayPal.me ufficiale della responsabile, es. "NomeCognome")
  // Lascia vuoto "" per mantenere il pulsante di pagamento disattivato in sicurezza
  PAYPAL_ME_HANDLE: "",

  // 3. CONTATTI UFFICIALI & COMMUNITY WHATSAPP
  WHATSAPP_INVITE_URL: "",
  CONTACT_EMAIL: ""
};
