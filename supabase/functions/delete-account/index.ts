import { createClient } from 'npm:@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

function reply(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

function required(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new Error(`Missing ${name}`);
  return value;
}

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }
  if (request.method !== 'POST') {
    return reply({ error: 'Method not allowed.' }, 405);
  }

  const token = (request.headers.get('Authorization') ?? '').replace(
    /^Bearer\s+/i,
    '',
  );
  if (!token) return reply({ error: 'Unauthorized.' }, 401);

  try {
    const url = required('SUPABASE_URL');
    const anonKey =
      Deno.env.get('SUPABASE_ANON_KEY') ??
      Deno.env.get('SUPABASE_PUBLISHABLE_KEY');
    const serviceKey =
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ??
      Deno.env.get('SUPABASE_SECRET_KEY');
    if (!anonKey || !serviceKey) {
      throw new Error('Missing Supabase server keys');
    }

    // Resolve the caller from their JWT; the service key is never exposed to
    // the client and no user id is accepted from the request body.
    const caller = createClient(url, anonKey, {
      global: { headers: { Authorization: `Bearer ${token}` } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data, error } = await caller.auth.getUser(token);
    if (error || !data.user) return reply({ error: 'Unauthorized.' }, 401);

    const admin = createClient(url, serviceKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const bucket = admin.storage.from('wardrobe-media');

    // Photos live at <user>/<item>/<uuid>.png. Remove them before deleting the
    // owner so an interrupted request can be retried to completion.
    const files: string[] = [];
    async function collect(prefix: string): Promise<void> {
      let offset = 0;
      while (true) {
        const { data: page, error: listError } = await bucket.list(prefix, {
          limit: 100,
          offset,
          sortBy: { column: 'name', order: 'asc' },
        });
        if (listError) throw listError;
        if (!page?.length) return;
        for (const entry of page) {
          const path = `${prefix}/${entry.name}`;
          // The Storage API returns null ids for nested folders.
          if ((entry as { id?: string | null }).id == null) {
            await collect(path);
          } else {
            files.push(path);
          }
        }
        if (page.length < 100) return;
        offset += page.length;
      }
    }

    await collect(data.user.id);
    for (let index = 0; index < files.length; index += 100) {
      const { error: removeError } = await bucket.remove(
        files.slice(index, index + 100),
      );
      if (removeError) throw removeError;
    }

    const { error: deleteError } = await admin.auth.admin.deleteUser(
      data.user.id,
    );
    if (deleteError) throw deleteError;

    return reply({ deleted: true });
  } catch (error) {
    console.error('delete-account failed', error);
    return reply(
      { error: 'Could not delete the account. Try again.' },
      500,
    );
  }
});
