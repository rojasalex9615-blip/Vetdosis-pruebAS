// VetDosis Stripe launch QA route. Fail closed until explicitly configured in Pruebas.
import { betaAccess } from "../_shared/beta_access.ts";
import { createClient } from "@supabase/supabase-js";
import {readQaConfig,checkoutRoute,edgeDb} from "../_shared/paid_launch_routes.mjs";
Deno.serve(async (req) => {
  let config;
  try { config=readQaConfig((name:string)=>Deno.env.get(name)); }
  catch { return new Response(JSON.stringify({error:"billing_not_configured"}),{status:503,headers:{"Content-Type":"application/json","Cache-Control":"no-store"}}); }
  if(!config) return await checkoutRoute(req,{config:null,authenticate:async()=>null});
  const service=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const anon=Deno.env.get("SUPABASE_ANON_KEY");
  if(!service||!anon) return new Response(JSON.stringify({error:"billing_not_configured"}),{status:503,headers:{"Content-Type":"application/json","Cache-Control":"no-store"}});
  // Instantiate the service client only after explicit QA project and test key guards.
  const server=createClient(config.supabaseUrl,service,{auth:{persistSession:false}});
  return await checkoutRoute(req,{config,db:edgeDb(server),authenticate:async(authorization:string,build:string,requestId:string)=>{
    const user=createClient(config.supabaseUrl,anon,{
      global:{headers:{Authorization:authorization,"x-vetdosis-build":build}},
      auth:{persistSession:false},
    });
    const {data:identity,error:authError}=await user.auth.getUser();
    if(authError||!identity.user) return {error:"authentication_required"};
    if(!await betaAccess(user,true))return null;
    const {data:r,error}=await user.rpc("billing_request_read",{p_id:requestId});
    if(error||!r||r.id!==requestId||r.requested_by!==identity.user.id)return null;
    if(!await betaAccess(user,true,r.clinic_id))return null;
    return {actor:identity.user.id,request:r};
  }});
});
