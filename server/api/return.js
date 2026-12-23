// GET /api/return : page affichée par SasPay après un paiement réussi.
export function GET() {
  const html = `<!DOCTYPE html>
<html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>N23 Pronos - Paiement reçu</title>
<style>body{margin:0;min-height:100vh;display:grid;place-items:center;font-family:system-ui,sans-serif;
background:linear-gradient(#E8590C,#160800);color:#fff;text-align:center;padding:24px;box-sizing:border-box}
h1{font-size:24px;margin:0 0 12px}p{font-size:16px;line-height:1.5;margin:0 auto;max-width:340px}</style></head>
<body><main><h1>Paiement reçu ✅</h1>
<p>Retournez dans l'application N23 Pronos : votre accès VIP s'active automatiquement dans quelques secondes.</p>
</main></body></html>`;
  return new Response(html, { headers: { 'content-type': 'text/html; charset=utf-8' } });
}
