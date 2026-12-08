"""Export Part 1 (Vanilla) hardware test vectors from VGG16_quant squeezed layer (features[27]).

Generates:
  - activation.txt      (36 padded 6x6x8 4-bit input words, 32-bit binary)
  - weight_kij0..8.txt  (8 words per kernel position, 32-bit binary)
  - psum.txt            (16 post-ReLU 4x4x8 16-bit output words, 128-bit binary)
  - acc_address.txt     (144 11-bit psum SRAM addresses for 4x4x9 accumulation)
"""

import argparse
import os
import torch
import torch.nn as nn
import torch.nn.functional as F
import torchvision
import torchvision.transforms as transforms

from models import VGG16_quant, QuantConv2d


def to_twos_comp_bin(val: int, bits: int) -> str:
    return format(int(val) & ((1 << bits) - 1), f"0{bits}b")


def pack_8ch_bin(arr_8, bits_per_ch: int) -> str:
    return "".join(to_twos_comp_bin(arr_8[c], bits_per_ch) for c in range(7, -1, -1))


def parse_vgg_blocks(features):
    blocks = []
    mods = list(features)
    i = 0
    while i < len(mods):
        if isinstance(mods[i], (nn.Conv2d, QuantConv2d)):
            conv = mods[i]
            bn = None
            pool = None
            i += 1
            if i < len(mods) and isinstance(mods[i], nn.BatchNorm2d):
                bn = mods[i]
                i += 1
            if i < len(mods) and isinstance(mods[i], nn.ReLU):
                i += 1
            if i < len(mods) and isinstance(mods[i], nn.MaxPool2d):
                pool = mods[i]
                i += 1
            blocks.append((conv, bn, pool))
        else:
            i += 1
    return blocks


def export_part1(ckpt_path: str, data_dir: str, out_dir: str, image_idx: int = 0):
    os.makedirs(out_dir, exist_ok=True)
    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")

    model = VGG16_quant().to(device)
    ckpt = torch.load(ckpt_path, map_location=device)
    state_dict = ckpt["state_dict"] if isinstance(ckpt, dict) and "state_dict" in ckpt else ckpt
    model.load_state_dict(state_dict)
    model.eval()

    normalize = transforms.Normalize(mean=[0.491, 0.482, 0.447], std=[0.247, 0.243, 0.262])
    test_dataset = torchvision.datasets.CIFAR10(
        root=data_dir,
        train=False,
        download=True,
        transform=transforms.Compose([transforms.ToTensor(), normalize]),
    )
    img, _ = test_dataset[image_idx]

    blocks = parse_vgg_blocks(model.features)
    conv_27 = blocks[8][0]  # Squeezed 8 -> 8 layer (features[27], no BN)
    hook_in = []
    handle = conv_27.register_forward_pre_hook(lambda m, inp: hook_in.append(inp[0].detach()))
    with torch.no_grad():
        _ = model(img.unsqueeze(0).to(device))
    handle.remove()

    header = "#comment1\n#comment2\n#comment3\n"
    with torch.no_grad():
        dw = conv_27.weight_quant.wgt_alpha.detach().double() / 7.0
        dx = conv_27.act_alpha.detach().double() / 15.0
        w_int = torch.round(conv_27.weight_quant(conv_27.weight).detach().double() / dw).to(torch.int64).cpu()
        x_int = torch.round(conv_27.act_alq(hook_in[0], conv_27.act_alpha).detach().double() / dx).to(torch.int64).cpu()

        # Pad 4x4 -> 6x6 (padding=1)
        x_pad = F.pad(x_int[0], (1, 1, 1, 1), mode="constant", value=0)  # [8, 6, 6]
        with open(os.path.join(out_dir, "activation.txt"), "w") as fa:
            fa.write(header)
            for h in range(6):
                for w in range(6):
                    fa.write(pack_8ch_bin(x_pad[:, h, w].tolist(), 4) + "\n")

        # Export 9 kernel positions: weight_kij0.txt .. weight_kij8.txt
        for kij in range(9):
            u, v = kij // 3, kij % 3
            with open(os.path.join(out_dir, f"weight_kij{kij}.txt"), "w") as fw:
                fw.write(header)
                for o_ch in range(8):
                    fw.write(pack_8ch_bin(w_int[o_ch, :, u, v].tolist(), 4) + "\n")

        # Golden post-ReLU psum (4x4x8, 16-bit per channel)
        psum_int = F.conv2d(x_int.double(), w_int.double(), padding=1).to(torch.int64)[0]  # [8, 4, 4]
        psum_relu = torch.clamp(psum_int, min=0)
        with open(os.path.join(out_dir, "psum.txt"), "w") as fp:
            fp.write(header)
            for oh in range(4):
                for ow in range(4):
                    fp.write(pack_8ch_bin(psum_relu[:, oh, ow].tolist(), 16) + "\n")

        # Accumulation address schedule for 4x4 output pixels x 9 kernel positions
        with open(os.path.join(out_dir, "acc_address.txt"), "w") as facc:
            for oh in range(4):
                for ow in range(4):
                    for kij in range(9):
                        u, v = kij // 3, kij % 3
                        addr = kij * 36 + (oh + u) * 6 + (ow + v)
                        facc.write(format(addr, "011b") + "\n")

    print(f"Exported Part 1 hardware vectors to {os.path.abspath(out_dir)}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Export Part 1 hardware simulation vectors.")
    parser.add_argument("--ckpt", default="result/vgg16_quant/model_best.pth.tar")
    parser.add_argument("--data-dir", default="./data")
    parser.add_argument("--out-dir", default="../hardware/sim")
    parser.add_argument("--image-idx", type=int, default=0)
    args = parser.parse_args()
    export_part1(args.ckpt, args.data_dir, args.out_dir, args.image_idx)
