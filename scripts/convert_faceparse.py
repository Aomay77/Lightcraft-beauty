# Rewrite yakhyo/face-parsing resnet18 (BiSeNet, 512x512) into ops LightCraft's runtime runs:
# fixed shape, GlobalAveragePool, nearest Resize by constant scales, no Concat, logits at 1/8 output.
import sys, onnx, onnxsim, numpy as np
from onnx import helper, numpy_helper
src, dst = sys.argv[1], sys.argv[2]
m, ok = onnxsim.simplify(onnx.load(src), overwrite_input_shapes={'input': [1, 3, 512, 512]})
assert ok
g = m.graph
init = {i.name: i for i in g.initializer}
shapes = {}
from onnx import shape_inference
mi = shape_inference.infer_shapes(m)
for v in list(mi.graph.value_info) + list(mi.graph.input) + list(mi.graph.output):
    shapes[v.name] = [d.dim_value for d in v.type.tensor_type.shape.dim]
new_nodes = []
consumers = {}
for n in g.node:
    for i in n.input: consumers.setdefault(i, []).append(n)
skip = set()
extra_init = []
for n in g.node:
    if id(n) in skip: continue
    if n.op_type == 'AveragePool':
        s = shapes[n.input[0]]
        k = [a for a in n.attribute if a.name == 'kernel_shape'][0].ints
        assert list(k) == s[2:], (k, s)
        new_nodes.append(helper.make_node('GlobalAveragePool', [n.input[0]], list(n.output), name=n.name))
    elif n.op_type == 'Resize':
        mode = [a for a in n.attribute if a.name == 'mode'][0].s
        if mode == b'linear':
            continue  # the final upsampling: done by LightCraft
        sizes = numpy_helper.to_array(init[n.input[3]])
        s_in = shapes[n.input[0]]
        sc = np.array([1, 1, sizes[2] / s_in[2], sizes[3] / s_in[3]], np.float32)
        assert all(float(v).is_integer() for v in sc)
        name = n.name + '_scales'
        extra_init.append(numpy_helper.from_array(sc, name))
        new_nodes.append(helper.make_node('Resize', [n.input[0], '', name], list(n.output), name=n.name,
                                          mode='nearest', coordinate_transformation_mode='asymmetric', nearest_mode='floor'))
    elif n.op_type == 'Concat':
        cons = consumers[n.output[0]]
        assert len(cons) == 1 and cons[0].op_type == 'Conv'
        conv = cons[0]; skip.add(id(conv))
        a, b = n.input
        ca = shapes[a][1]
        W = numpy_helper.to_array(init[conv.input[1]])
        wa, wb = W[:, :ca].copy(), W[:, ca:].copy()
        extra_init += [numpy_helper.from_array(wa, conv.name + '_wa'), numpy_helper.from_array(wb, conv.name + '_wb')]
        attrs = list(conv.attribute)
        na = helper.make_node('Conv', [a, conv.name + '_wa'] + list(conv.input[2:3]), [conv.name + '_ya'], name=conv.name + '_a'); na.attribute.extend(attrs)
        nb = helper.make_node('Conv', [b, conv.name + '_wb'], [conv.name + '_yb'], name=conv.name + '_b'); nb.attribute.extend(attrs)
        new_nodes += [na, nb, helper.make_node('Add', [conv.name + '_ya', conv.name + '_yb'], list(conv.output), name=conv.name + '_sum')]
    elif n.op_type == 'MaxPool' and any(a.name == 'pads' and any(a.ints) for a in n.attribute):
        # its input comes from a Relu (>= 0): zero padding gives the same maxima as -inf padding
        pads = [a for a in n.attribute if a.name == 'pads'][0].ints
        t, l, b, r = pads
        name = n.name + '_pads'
        extra_init.append(numpy_helper.from_array(np.array([0, 0, t, l, 0, 0, b, r], np.int64), name))
        new_nodes.append(helper.make_node('Pad', [n.input[0], name], [n.name + '_padded'], name=n.name + '_pad', mode='constant'))
        attrs = [a for a in n.attribute if a.name not in ('pads', 'ceil_mode', 'dilations')]
        mp = helper.make_node('MaxPool', [n.name + '_padded'], list(n.output), name=n.name); mp.attribute.extend(attrs)
        new_nodes.append(mp)
    else:
        new_nodes.append(n)
# output: the main head's logits (before its upsampling)
main = [n for n in g.node if n.op_type == 'Resize' and n.output[0] == 'output'][0].input[0]
del g.node[:]; g.node.extend(new_nodes)
g.initializer.extend(extra_init)
del g.output[:]
g.output.extend([helper.make_tensor_value_info('logits', onnx.TensorProto.FLOAT, [1, 19, 64, 64])])
for n in g.node:
    n.output[:] = ['logits' if o == main else o for o in n.output]
    n.input[:] = ['logits' if i == main else i for i in n.input]
# prune
needed = {'logits'}; keep = []
for n in reversed(list(g.node)):
    if any(o in needed for o in n.output):
        keep.append(n); needed.update(i for i in n.input if i)
keep.reverse(); del g.node[:]; g.node.extend(keep)
used = {i for n in g.node for i in n.input}
inits = [i for i in g.initializer if i.name in used]; del g.initializer[:]; g.initializer.extend(inits)
del g.value_info[:]
m.opset_import[0].version = max(m.opset_import[0].version, 13)
onnx.checker.check_model(m)
onnx.save(m, dst)
import collections; print(collections.Counter(n.op_type for n in g.node))
