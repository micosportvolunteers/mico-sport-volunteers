# MiCo Sport Volunteers — Documentazione Tecnica e Sicurezza Database (v17)

## Aggiornamenti di sicurezza nella v17
La **v17** perfeziona l'integrità del registro di audit e l'idempotenza dell'installazione database (`schema_supabase.sql`):

1. **Audit Log esclusivamente server-side (Zero inserimenti manuali):**
   - Revocati i permessi `INSERT, UPDATE, DELETE` su `public.audit_log` per i ruoli `anon` e `authenticated` e rimossa qualsiasi policy `INSERT`.
   - Il tracciamento è delegato interamente ai trigger `SECURITY DEFINER` (`auto_log_table_changes()`) collegati a `events`, `profiles`, `volunteer_applications`, `organization_requests`, `news` e `resources`.
   - Anche `console-admin.html` opera in sola lettura (`SELECT` riservata al ruolo `admin`) sul registro delle attività.
2. **Idempotenza dello script SQL:**
   - Tutte le policy e i trigger sono preceduti da `drop policy if exists` e `drop trigger if exists`, consentendo di rieseguire `schema_supabase.sql` più volte senza errori.
3. **Protezione sottomissioni pubbliche e separazione ruoli:**
   - Confermati il vincolo `status = 'nuova'` e `privacy_accepted = true` sulle sottomissioni pubbliche e la verifica obbligatoria del profilo attivo (`public.profiles`) con separazione tra `admin` e `collaborator`.
