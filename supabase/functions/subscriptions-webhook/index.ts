// Isolated test-mode Stripe webhook. Never dispatch into the legacy metadata-only RPC.
import {createClient} from "@supabase/supabase-js";
import {readQaConfig,webhookRoute,edgeDb} from "../_shared/paid_launch_routes.mjs";
Deno.serve(async(req)=>{
  let config;
  try{config=readQaConfig((name:string)=>Deno.env.get(name));}
  catch{return new Response(JSON.stringify({error:"billing_not_configured"}),{status:503,headers:{"Content-Type":"application/json","Cache-Control":"no-store"}});}
  if(!config)return await webhookRoute(req,{config:null});
  const service=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if(!service)return new Response(JSON.stringify({error:"billing_not_configured"}),{status:503,headers:{"Content-Type":"application/json","Cache-Control":"no-store"}});
  const server=createClient(config.supabaseUrl,service,{auth:{persistSession:false}});
  return await webhookRoute(req,{config,db:edgeDb(server)});
});
