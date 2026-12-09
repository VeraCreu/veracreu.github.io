# Vera Creu

Web/PWA de la banda de cornetas y tambores de la Vera Creu de Oliva: partituras por voz con
desplazamiento automático, agenda de ensayos y salidas, asistencia, invitados con contraseña y
panel de administración. Frontend en un único `index.html`; datos, usuarios y archivos en Supabase.

## Puesta en marcha

1. **Base de datos.** En Supabase → *SQL Editor* → *New query*, pega `supabase/schema.sql` entero y *Run*.
2. **Registro sin correo.** Supabase → *Authentication* → *Sign In / Providers* → *Email*: desactiva **Confirm email**.
3. **Primer administrador.** Abre la web, regístrate, y en el *SQL Editor* ejecuta `supabase/hacer_admin.sql`
   (con tu usuario). Cierra sesión y vuelve a entrar.
4. **Keep-alive.** En GitHub → *Settings* → *Secrets and variables* → *Actions* → *New repository secret*:
   `SUPABASE_URL` (la Project URL) y `SUPABASE_ANON_KEY` (la clave *publishable*).
   Después, pestaña *Actions* → *Keep-alive Supabase* → *Run workflow* para comprobar que sale en verde.
5. **Hosting.** Cloudflare Pages o Netlify, conectado a este repositorio: sin comando de build y
   carpeta de salida la raíz (`/`).
6. **Partituras.** Gestión → Marchas y partituras → *Importar en bloque*.

## Notas

- Los usuarios se guardan como `usuario@veracreu.app` (constante `EMAIL_DOMAIN` en `index.html`).
  Si Supabase rechazara ese dominio al registrarse, cámbialo por otro.
- Supabase limita los registros e inicios de sesión por IP (30 cada 5 minutos por defecto). Si se
  apunta mucha gente a la vez desde la misma wifi, súbelo en *Authentication → Rate Limits*.
- Las partituras están en una carpeta pública con nombres aleatorios imposibles de adivinar: solo se
  conocen a través de la app (socios aprobados o invitados con contraseña).
- Cada partitura abierta se guarda en el móvil, así que vuelve a abrirse sin cobertura.
- Números de pistones del trombón: la tabla está en `index.html` (`F_OFF`).
