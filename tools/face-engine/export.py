"""Writes the two model files for engine.c from the official OpenCV Zoo files.

  pip install onnx numpy
  python3 export.py <folder with the .onnx files> <output folder>

Inputs (github.com/opencv/opencv_zoo, checked by hash):
  face_detection_yunet_2023mar.onnx       MIT
  face_recognition_sface_2021dec.onnx     Apache-2.0
SFace weights are stored as 8-bit numbers with one scale per output (10 MB
instead of 39 MB); the calculation itself stays float32.
"""
import hashlib
import struct
import sys

import numpy as np
import onnx
from onnx import helper, numpy_helper

CONV3, DW3, PW, POOL, UPADD, GEMM = 1, 2, 3, 4, 5, 6
RELU, PRELU = 1, 2
SHA = {
    "face_detection_yunet_2023mar.onnx": "8f2383e4dd3cfbb4553ea8718107fc0423210dc964f9f4280604804ed2552fa4",
    "face_recognition_sface_2021dec.onnx": "0ba9fbfa01b5270c96627c4ef784da859931e02f04419c829e83484087c34e79",
}


def load(folder, name):
    data = open(f"{folder}/{name}", "rb").read()
    assert hashlib.sha256(data).hexdigest() == SHA[name], f"{name} is not the expected file"
    g = onnx.load_from_string(data).graph
    return g, {i.name: numpy_helper.to_array(i) for i in g.initializer}


def attrs(n):
    return {a.name: helper.get_attribute_value(a) for a in n.attribute}


def layers(g, w):
    """Graph nodes to layers {op, a, b, out, W, bias, slope, act, stride}."""
    out, by, alias = [], {}, {}
    name = lambda t: alias.get(t, t)

    def add(o, **k):
        d = dict(op=0, a=None, b=None, out=o, W=None, bias=None, slope=None, act=0, stride=1)
        d.update(k)
        out.append(d)
        by[o] = d
        return d

    def bn(n):
        gamma, beta, mean, var = (w[i].astype(np.float64) for i in n.input[1:])
        s = gamma / np.sqrt(var + attrs(n)["epsilon"])
        return s, beta - mean * s

    pre = None
    up = {}
    for n in g.node:
        x = name(n.input[0])
        o = n.output[0]
        k = attrs(n)
        if n.op_type in ("Sub", "Mul") and x == g.input[0].name:  # picture scaling: done by the caller
            alias[o] = x
        elif n.op_type == "Conv":
            W = w[n.input[1]].astype(np.float64)
            b = w[n.input[2]].astype(np.float64) if len(n.input) > 2 else np.zeros(W.shape[0])
            size, group = W.shape[2], k["group"]
            op = PW if size == 1 else DW3 if group == W.shape[0] else CONV3
            assert k["strides"][0] == k["strides"][1] and (size == 1 or k["pads"] == [1, 1, 1, 1])
            assert op == CONV3 and group == 1 or op != CONV3
            add(o, op=op, a=x, W=W, bias=b, stride=k["strides"][0])
        elif n.op_type == "BatchNormalization":
            s, t = bn(n)
            d = by.get(x)
            if d and d["op"] in (CONV3, DW3, PW, GEMM) and not d["act"]:
                d["W"] = d["W"] * s.reshape((-1,) + (1,) * (d["W"].ndim - 1))
                d["bias"] = d["bias"] * s + t
            else:  # the one before the fully connected layer
                pre = (s, t)
            alias[o] = x
        elif n.op_type in ("Relu", "PRelu"):
            d = by[x]
            d["act"] = RELU if n.op_type == "Relu" else PRELU
            d["slope"] = None if n.op_type == "Relu" else w[n.input[1]].reshape(-1)
            alias[o] = x
        elif n.op_type == "MaxPool":
            assert k["kernel_shape"] == [2, 2] and k["strides"] == [2, 2]
            add(o, op=POOL, a=x, stride=2)
        elif n.op_type == "Resize":
            up[o] = x
        elif n.op_type == "Add":
            add(o, op=UPADD, a=x, b=up[n.input[1]])
        elif n.op_type in ("Dropout", "Flatten", "Transpose", "Reshape", "Sigmoid"):
            alias[o] = x
        elif n.op_type == "Gemm":
            W, b = w[n.input[1]].astype(np.float64), w[n.input[2]].astype(np.float64)
            c = len(pre[0])
            W = W.reshape(W.shape[0], c, -1)
            b = b + (W * pre[1][None, :, None]).sum((1, 2))
            W = (W * pre[0][None, :, None]).transpose(0, 2, 1).reshape(W.shape[0], -1)  # to h, w, c order
            add(o, op=GEMM, a=x, W=W, bias=b)
        else:
            raise SystemExit(f"unknown layer {n.op_type}")
    return out, [name(o.name) for o in g.output], g.input[0].name


def write(path, ls, outs, inp, small):
    # Tensors that are finished give their slot to the next one.
    last = {}
    for i, d in enumerate(ls):
        for t in (d["a"], d["b"]):
            last[t] = i
    for t in outs:
        last[t] = len(ls)
    slot, free, count = {inp: 0}, [], 1
    chans = {inp: 3}
    ops, blob = [], bytearray()
    base = 16 + 64 + 48 * len(ls)

    def put(a):
        while (base + len(blob)) % 16:
            blob.append(0)
        at = base + len(blob)
        blob.extend(a.tobytes())
        return at

    f32 = lambda a: np.ascontiguousarray(a, np.float32)
    for i, d in enumerate(ls):
        if free:
            s = free.pop()
        else:
            s, count = count, count + 1
        slot[d["out"]] = s
        for t in {d["a"], d["b"]} - {None, inp}:
            if last[t] == i:
                free.append(slot[t])
        cin = chans[d["a"]]
        cout = cin if d["W"] is None else d["W"].shape[0]
        chans[d["out"]] = cout
        W, at, sc = d["W"], 0, 0
        if d["op"] == GEMM:
            cin = W.shape[1]
        if d["op"] in (GEMM, PW) and small:
            scale = np.abs(W.reshape(cout, -1)).max(1) / 127
            scale[scale == 0] = 1
            q = np.rint(W.reshape(cout, -1) / scale[:, None]).astype(np.int8)
            at, sc = put(q if d["op"] == GEMM else np.ascontiguousarray(q.T)), put(f32(scale))
        elif d["op"] == PW:
            at = put(f32(W.reshape(cout, cin).T))
        elif d["op"] == DW3:
            at = put(f32(W.reshape(cout, 9).T))
        elif d["op"] == CONV3:
            at = put(f32(W.transpose(2, 3, 1, 0).reshape(-1, cout)))
        ops.append((d["op"], slot[d["a"]], slot.get(d["b"], 0), s, cin, cout, d["stride"], d["act"], at, sc,
                    put(f32(d["bias"])) if d["bias"] is not None else 0,
                    put(f32(d["slope"])) if d["slope"] is not None else 0))
    o16 = [slot[t] for t in outs] + [0] * (16 - len(outs))
    with open(path, "wb") as f:
        f.write(struct.pack("<4i16i", 0x46414345, len(ops), count, len(outs), *o16))
        for o in ops:
            f.write(struct.pack("<12i", *o))
        f.write(blob)
    print(path, len(ls), "layers", count, "slots", hashlib.sha256(open(path, "rb").read()).hexdigest())


if __name__ == "__main__":
    src, dst = sys.argv[1:]
    for name, out, small in (("face_detection_yunet_2023mar.onnx", "yunet.bin", False),
                             ("face_recognition_sface_2021dec.onnx", "sface.bin", True)):
        ls, outs, inp = layers(*load(src, name))
        write(f"{dst}/{out}", ls, outs, inp, small)
