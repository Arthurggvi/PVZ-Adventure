import json, pathlib, hashlib, collections, math, statistics
ROOT = pathlib.Path(r'D:\Dev\PvZ\_review\native_diagnosis_20261203')
def stat(values):
    if not values: return None
    v=sorted(values)
    return {'n':len(v),'mean':statistics.mean(v),'p50':statistics.median(v),'p95':v[max(0,math.ceil(.95*len(v))-1)],'min':v[0],'max':v[-1],'sum':sum(v)}
def engine_time(d):
    return ((d[0]*60+d[1])*60+d[2])+d[3]/1000
def run(name):
    path=ROOT/name/'profiler.jsonl'
    h=hashlib.sha256(); counts=collections.Counter(); signatures={}; frames=[]; visuals=[]; totals=[]; errors=[]; decode_errors=[]; markers={}; post=False; postcounts=collections.Counter(); pre_sig=set(); post_sig=set()
    with path.open('rb') as f:
        for raw in f:
            h.update(raw); e=json.loads(raw); m=e.get('message'); d=e.get('data',[])
            if m: counts[m]+=1
            if e.get('event')=='decode_error': decode_errors.append(e)
            if m and m.startswith('diagnosis:'):
                markers[m]={'data':d,'sequence':e['sequence']}
            if m=='diagnosis:end':post=True
            if post and m:postcounts[m]+=1
            if m=='servers:function_signature':
                signatures[d[1]]=d[0]; (post_sig if post else pre_sig).add(d[1])
            if m=='servers:profile_frame':frames.append(e['parsed'])
            if m=='visual:profile_frame':visuals.append(e['parsed'])
            if m=='servers:profile_total':totals.append(e['parsed'])
            if m=='error':
                errors.append({'code':d[7],'description':d[8],'warning':d[9],'engine_time_s':engine_time(d),'source_file':d[4],'source_line':d[6],'sequence':e['sequence'],'after_end_marker':post})
    begin=markers['diagnosis:begin']['data'][0]; end=markers['diagnosis:end']['data'][0]
    lo=begin['frame']; hi=end['frame']; expect=set(range(lo+1,hi))
    selected=[f for f in frames if lo<f['frame_number']<hi]
    selectedv=[f for f in visuals if lo<f['frame_number']<hi]
    framecounts=collections.Counter(f['frame_number'] for f in selected); vcounts=collections.Counter(f['frame_number'] for f in selectedv)
    natives=collections.defaultdict(lambda:{'calls':0,'elapsed_total_s':0.0,'retained_script_prefixes':set(),'frames_present':set()})
    scripts=collections.defaultdict(lambda:{'calls':0,'inclusive_elapsed_s':0.0,'reported_self_s':0.0,'reported_internal_s':0.0,'per_frame_call_histogram':collections.Counter()})
    unresolved_receive=0; unresolved_final=0; selected_rows=0
    seen=set()
    for f in selected:
        number=f['frame_number']
        if number in seen:continue
        seen.add(number)
        for row in f['functions']:
            selected_rows+=1
            if not row.get('signature'):unresolved_receive+=1
            sig=row.get('signature') or signatures.get(row['signature_id'])
            if not sig:unresolved_final+=1;continue
            parts=sig.rsplit('::',2)
            if len(parts)==3 and parts[1]=='0':
                entry=natives[parts[2]];entry['calls']+=row['calls'];entry['elapsed_total_s']+=row['total_s'];entry['retained_script_prefixes'].add(parts[0]);entry['frames_present'].add(number)
            elif any(s in sig for s in ['torchwood_pass_visual.gd','cactus_attack_preview.gd','bullet_006_pea_fire.gd','cactus_attack_visual.gd','fire_explosion_visual.gd']):
                entry=scripts[sig];entry['calls']+=row['calls'];entry['inclusive_elapsed_s']+=row['total_s'];entry['reported_self_s']+=row['self_s'];entry['reported_internal_s']+=row['internal_s'];entry['per_frame_call_histogram'][row['calls']]+=1
    native_rows=[]
    for key,value in natives.items():
        prefixes=sorted(value['retained_script_prefixes'])
        native_rows.append({'method':key,'calls':value['calls'],'inclusive_elapsed_s':value['elapsed_total_s'],'calls_per_selected_server_frame':value['calls']/len(seen),'inclusive_ms_per_selected_server_frame':value['elapsed_total_s']*1000/len(seen),'retained_script_prefix_count':len(prefixes),'retained_script_prefix_examples':prefixes[:3],'frames_present':len(value['frames_present'])})
    metrics=collections.defaultdict(list); visual_paired=[]; main_indices=collections.Counter(); unmatched=0
    seen_visual=set()
    for f in selectedv:
        if f['frame_number'] in seen_visual:continue
        seen_visual.add(f['frame_number'])
        areas=f['areas']; base=areas[0]; viewport=None; canvas=None; canvas_data=None; last_canvases={}; viewport_ends=[]; culls=[]; renders=[]; mainc2=None
        for a in areas:
            n=a['name']
            if n.startswith('> Render Viewport '):viewport=n.rsplit(' ',1)[1]
            elif n.startswith('> Render Canvas '):
                canvas=n.rsplit(' ',1)[1];canvas_data={'begin':a,'viewport':viewport,'canvas':canvas}
            elif n=='Cull CanvasItem Tree' and canvas_data is not None:canvas_data['cull']=a
            elif n=='Render CanvasItems' and canvas_data is not None:canvas_data['render']=a
            elif n.startswith('< Render Canvas ') and canvas_data is not None:
                last_canvases[viewport]=a
                if 'cull' in canvas_data and 'render' in canvas_data:
                    cu=canvas_data['render']['cpu_timestamp_ms']-canvas_data['cull']['cpu_timestamp_ms']
                    re=a['cpu_timestamp_ms']-canvas_data['render']['cpu_timestamp_ms']
                    culls.append(cu);renders.append(re)
                    if viewport=='5' and canvas_data['canvas']=='2':
                        mainc2={'cull_cpu_ms':cu,'render_canvasitems_cpu_ms':re,'canvas_total_cpu_ms':a['cpu_timestamp_ms']-canvas_data['begin']['cpu_timestamp_ms'],'canvas_gpu_timestamp_span_ms':a['gpu_timestamp_ms']-canvas_data['begin']['gpu_timestamp_ms']}
                else:unmatched+=1
                canvas_data=None;canvas=None
            elif n.startswith('< Render Viewport '):viewport_ends.append((n.rsplit(' ',1)[1],a))
        internal=next((a for a in reversed(areas) if a['name']=='Internal End'),None)
        if internal:
            metrics['internal_end_cpu_timestamp_ms'].append(internal['cpu_timestamp_ms']-base['cpu_timestamp_ms'])
            metrics['internal_end_gpu_timestamp_ms'].append(internal['gpu_timestamp_ms']-base['gpu_timestamp_ms'])
        metrics['all_canvases_cull_tree_cpu_ms'].append(sum(culls))
        metrics['all_canvases_render_canvasitems_cpu_ms'].append(sum(renders))
        if mainc2:
            for k,v in mainc2.items():metrics['viewport5_canvas2_'+k].append(v)
        if viewport_ends:
            index,ve=viewport_ends[-1];last=last_canvases.get(index);main_indices[index]+=1
            if last:
                values={'before_screen_blit_cpu_timestamp_span_ms':last['cpu_timestamp_ms']-base['cpu_timestamp_ms'],'before_screen_blit_gpu_timestamp_span_ms':last['gpu_timestamp_ms']-base['gpu_timestamp_ms'],'completion_blit_swap_tail_cpu_ms':ve['cpu_timestamp_ms']-last['cpu_timestamp_ms'],'completion_blit_swap_tail_gpu_timestamp_span_ms':ve['gpu_timestamp_ms']-last['gpu_timestamp_ms']}
                for k,v in values.items():metrics[k].append(v)
                visual_paired.append({'frame':f['frame_number'],**values})
    total_rows=[r for f in totals for r in f['functions']]
    total_missing=[r['signature_id'] for r in total_rows if r['signature_id'] not in signatures]
    warnings=[e for e in errors if e['warning']];nonwarnings=[e for e in errors if not e['warning']]
    frame_elapsed=sum(f['frame_time_s'] for f in selected)
    native_top_time=sorted(native_rows,key=lambda r:r['inclusive_elapsed_s'],reverse=True)[:10]
    native_top_calls=sorted(native_rows,key=lambda r:r['calls'],reverse=True)[:10]
    visual_stats={k:stat(v) for k,v in metrics.items()}
    denominator=sum(metrics['internal_end_cpu_timestamp_ms'])
    ratios={'canvas_cull_and_render_cpu_intervals_percent_of_internal_cpu_span':100*(sum(metrics['all_canvases_cull_tree_cpu_ms'])+sum(metrics['all_canvases_render_canvasitems_cpu_ms']))/denominator if denominator else None,'before_screen_blit_cpu_span_percent_of_internal_cpu_span':100*sum(metrics['before_screen_blit_cpu_timestamp_span_ms'])/denominator if denominator else None,'completion_blit_swap_cpu_tail_percent_of_internal_cpu_span':100*sum(metrics['completion_blit_swap_tail_cpu_ms'])/denominator if denominator else None}
    focus=[]
    for sig,row in scripts.items():
        row['per_frame_call_histogram']=dict(sorted(row['per_frame_call_histogram'].items()))
        focus.append({'signature':sig,**row})
    return {'run':name,'input_path':str(path),'input_bytes':path.stat().st_size,'input_sha256':h.hexdigest(),'markers':markers,'window_wall_elapsed_s':(end['tick_usec']-begin['tick_usec'])/1e6,'marker_physics_step_difference':end.get('physics_frame',0)-begin.get('physics_frame',0),'coverage':{'selection_rule':'begin.frame < profile.frame_number < end.frame','expected_interior_frames':len(expect),'server_total_packets':len(frames),'selected_server_unique_frames':len(framecounts),'selected_server_missing':sorted(expect-set(framecounts)),'selected_server_duplicate_count':sum(n-1 for n in framecounts.values()),'selected_server_first':min(framecounts),'selected_server_last':max(framecounts),'selected_visual_unique_frames':len(vcounts),'selected_visual_missing':sorted(expect-set(vcounts)),'selected_visual_duplicate_count':sum(n-1 for n in vcounts.values()),'selected_visual_first':min(vcounts),'selected_visual_last':max(vcounts),'selected_function_rows':selected_rows,'selected_unresolved_rows_at_receive':unresolved_receive,'selected_unresolved_rows_after_all_signatures':unresolved_final,'decode_error_count':len(decode_errors),'max_selected_function_rows_in_one_frame':max(len(f['functions']) for f in selected),'sum_reported_selected_frame_time_s':frame_elapsed},'message_counts':dict(counts),'error_audit':{'error_envelope_count':len(errors),'warning_true_count':len(warnings),'warning_codes':dict(collections.Counter(e['code'] for e in warnings)),'warning_engine_time_range_s':[min(e['engine_time_s'] for e in warnings),max(e['engine_time_s'] for e in warnings)] if warnings else None,'nonwarning_packets':nonwarnings,'post_end_message_counts':dict(postcounts),'signatures_before_end':len(pre_sig),'signatures_after_end':len(post_sig),'profile_total_rows':len(total_rows),'profile_total_unresolved_rows':len(total_missing),'profile_total_unresolved_unique_ids':len(set(total_missing))},'global_native_method_count':len(native_rows),'global_native_top10_by_inclusive_elapsed':native_top_time,'global_native_top10_by_calls':native_top_calls,'visual':{'time_units':'milliseconds','p95_method':'nearest rank ceil(0.95*n), sorted ascending','main_viewport_index_counts':dict(main_indices),'unmatched_canvas_marker_count':unmatched,'per_frame_interval_statistics':visual_stats,'ratios_of_disjoint_cpu_intervals':ratios,'example_frame822':next((x for x in visual_paired if x['frame']==822),None)},'script_focus_rows':sorted(focus,key=lambda r:r['inclusive_elapsed_s'],reverse=True)[:15]}
result={'engine_version':'4.7.2.stable.official.ed1daf0bf','runs':[run('fixed_profile01'),run('free_profile01')]}
print('AUDIT_JSON_BEGIN')
print(json.dumps(result,ensure_ascii=True,separators=(',',':')))
print('AUDIT_JSON_END')
