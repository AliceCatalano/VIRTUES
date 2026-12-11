from pptx import Presentation
import os, json
p=Presentation('/home/acatalano/Downloads/VIRTUES_analysis_atlas.pptx')
idx={}
for i,s in enumerate(p.slides,1):
    for sh in s.shapes:
        if sh.shape_type==13:
            n=sh._element.xpath('.//p:cNvPr')[0].attrib.get('descr')
            if n and n.endswith('.png') and n not in idx:
                open('old/'+n,'wb').write(sh.image.blob); idx[n]=i
json.dump(idx,open('old_index.json','w'))
print(len(idx))
