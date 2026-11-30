// Deployed with JWT verification enabled. No caller-supplied user id is accepted.
const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-supabase-api-version, x-region',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const respond = (body: string | null, status: number): Response =>
  new Response(body, { status, headers: corsHeaders });
Deno.serve(async (request: Request): Promise<Response> => {
  try {
    if (request.method === 'OPTIONS') return respond(null, 204);
    if (request.method !== 'POST') return respond('Method not allowed', 405);
    const authorization = request.headers.get('Authorization');
    if (!authorization?.startsWith('Bearer ')) return respond('Unauthorized', 401);
    const base = Deno.env.get('SUPABASE_URL');
    const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
    if (!base || !serviceKey) return respond('Server configuration error', 500);
    const userResponse = await fetch(`${base}/auth/v1/user`, { headers: { apikey: serviceKey, Authorization: authorization } });
    if (!userResponse.ok) return respond('Unauthorized', 401);
    const user = await userResponse.json();
    if (typeof user.id !== 'string' || !/^[0-9a-f-]{36}$/i.test(user.id)) return respond('Unauthorized', 401);
    // Remove only objects enumerated by the caller-scoped RPC before deleting Auth.
    const objects: Array<{ bucket_id: string; name: string }> = [];
    for (let offset = 0; ; offset += 500) {
      const objectsResponse = await fetch(`${base}/rest/v1/rpc/my_account_storage_objects`, {
        method: 'POST', headers: { apikey: serviceKey, Authorization: authorization, 'Content-Type': 'application/json', Range: `${offset}-${offset + 499}` }, body: '{}',
      });
      if (!objectsResponse.ok) return respond('Storage enumeration failed', 500);
      const page: Array<{ bucket_id: string; name: string }> = await objectsResponse.json();
      objects.push(...page);
      if (page.length < 500) break;
    }
    for (const bucket of ['avatars', 'coach-gallery', 'verification-docs', 'chat-media']) {
      const paths = objects.filter((object) => object.bucket_id === bucket).map((object) => object.name);
      for (let index = 0; index < paths.length; index += 100) {
        const removal = await fetch(`${base}/storage/v1/object/${bucket}`, {
          method: 'DELETE', headers: { apikey: serviceKey, Authorization: `Bearer ${serviceKey}`, 'Content-Type': 'application/json' },
          body: JSON.stringify({ prefixes: paths.slice(index, index + 100) }),
        });
        if (!removal.ok) return respond('Storage cleanup failed', 500);
      }
    }
    const deleted = await fetch(`${base}/auth/v1/admin/users/${user.id}`, {
      method: 'DELETE', headers: { apikey: serviceKey, Authorization: `Bearer ${serviceKey}` },
    });
    if (!deleted.ok) return respond('Account deletion failed', 500);
    return respond(null, 204);
  } catch (_) {
    return respond('Account deletion failed', 500);
  }
});
