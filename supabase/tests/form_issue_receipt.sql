select id as doc,revision,pdf_hash from public.form_documents where branding->>'header'='Synthetic individual flow' \gset
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000170',false);
set role authenticated;
select public.form_issue_signed(:'doc',:revision,:'pdf_hash','[[0.1,0.2],[0.8,0.7],null]',true);
select public.form_issue_signed(:'doc',:revision,:'pdf_hash','[[0.1,0.2],[0.8,0.7],null]',true);
select set_config('test.doc',:'doc',false);
reset role;
set role service_role;
select set_config('test.receipt',public.form_issue_receipt(:'doc')::text,false);
reset role;
set role authenticated;
do $$declare r jsonb=current_setting('test.receipt')::jsonb;
begin
 if r->>'issuer' is distinct from 'Synthetic participant' or r->>'issued_at' is null
    or r->>'pdf_hash' is distinct from (public.form_read_pdf(current_setting('test.doc')::uuid)->>'hash')
    or r->'signature' is distinct from '[[0.1,0.2],[0.8,0.7],null]'::jsonb
    or has_function_privilege('authenticated','public.form_issue_receipt(uuid)','execute')
    or has_function_privilege('authenticated','public.form_document_finalize(uuid,integer,text)','execute')
 then raise exception 'invalid_receipt';end if;
 begin
   perform public.form_issue_signed(current_setting('test.doc')::uuid,(r->>'revision')::int,r->>'pdf_hash','[[0,0],[1,1]]',true);
   raise exception 'changed_signature_allowed';
 exception when others then if sqlerrm<>'signed_document_is_immutable' then raise; end if; end;
end$$;
reset role;
