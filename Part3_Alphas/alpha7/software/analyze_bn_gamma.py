import os
os.environ["KMP_DUPLICATE_LIB_OK"] = "TRUE"

import torch
import torch.nn as nn
import numpy as np

from models.vgg_quant import VGG16_quant


def load_checkpoint(model, ckpt_path):
    if not os.path.exists(ckpt_path):
        raise FileNotFoundError(ckpt_path)

    # Compatible across PyTorch 1.x ~ 2.6+
    try:
        ckpt = torch.load(ckpt_path, map_location='cpu', weights_only=False)
    except TypeError:
        ckpt = torch.load(ckpt_path, map_location='cpu')

    if isinstance(ckpt, dict):
        if 'state_dict' in ckpt:
            state_dict = ckpt['state_dict']
        elif 'model_state_dict' in ckpt:
            state_dict = ckpt['model_state_dict']
        elif 'net' in ckpt:
            state_dict = ckpt['net']
        elif 'model' in ckpt:
            state_dict = ckpt['model']
        else:
            state_dict = ckpt
    else:
        state_dict = ckpt

    new_state_dict = {}
    for k, v in state_dict.items():
        new_k = k[7:] if k.startswith('module.') else k
        new_state_dict[new_k] = v

    model.load_state_dict(new_state_dict, strict=True)


def analyze_bn_gamma(model, prune_ratios=(0.5, 0.7, 0.8), plot=True):
    bn_layers = []
    conv_idx = 0

    for idx, layer in enumerate(model.features):
        if isinstance(layer, nn.Conv2d) or 'Conv' in type(layer).__name__:
            conv_idx += 1
            last_conv_idx = conv_idx
            last_conv_ch = layer.out_channels
        elif isinstance(layer, nn.BatchNorm2d):
            gamma = layer.weight.detach().abs().cpu().float()
            bn_layers.append({
                'conv_idx': last_conv_idx,
                'layer_name': f'features.{idx}',
                'channels': last_conv_ch,
                'gamma': gamma
            })

    print("=" * 95)
    print(f"{'Conv#':<6} {'Layer':<13} {'Ch':<5} | "
          f"{'Min':<7} {'Q25':<7} {'Median':<7} {'Mean':<7} {'Max':<7} | "
          f"{'==0.00':<9} {'<0.05':<9} {'<0.10':<9}")
    print("-" * 95)

    all_gammas = []
    for info in bn_layers:
        g = info['gamma']
        all_gammas.append(g)
        c = info['channels']
        lt_000 = (g == 0.00).sum().item()
        lt_005 = (g < 0.05).sum().item()
        lt_010 = (g < 0.10).sum().item()

        print(f"Conv{info['conv_idx']:<2} {info['layer_name']:<13} {c:<5} | "
              f"{g.min().item():<7.4f} "
              f"{torch.quantile(g, 0.25).item():<7.4f} "
              f"{g.median().item():<7.4f} "
              f"{g.mean().item():<7.4f} "
              f"{g.max().item():<7.4f} | "
              f"{lt_000:<3}({lt_000/c*100:2.0f}%) "
              f"{lt_005:<3}({lt_005/c*100:2.0f}%) "
              f"{lt_010:<3}({lt_010/c*100:2.0f}%)")

    print("=" * 95)

    all_gammas_cat = torch.cat(all_gammas)
    sorted_gammas, _ = torch.sort(all_gammas_cat)
    total_ch = len(sorted_gammas)

    print("=" * 85)
    header = f"{'Conv#':<6} {'Orig':<6} | " + " | ".join([f"remove{int(r*100)}% (left{int((1-r)*100)}%)" for r in prune_ratios])
    print(header)
    print("-" * 85)

    thresholds = []
    for r in prune_ratios:
        th_idx = min(int(total_ch * r), total_ch - 1)
        thresholds.append(sorted_gammas[th_idx].item())

    for info in bn_layers:
        g = info['gamma']
        row = f"Conv{info['conv_idx']:<2} {info['channels']:<6} | "
        cols = []
        for th in thresholds:
            rem = (g > th).sum().item()
            rem_align8 = max(8, int(np.ceil(rem / 8.0) * 8)) if rem > 0 else 8
            cols.append(f"{rem:>3} (align8:{rem_align8:>3})")
        print(row + " | ".join(cols))
    print("=" * 85)

    if plot:
        try:
            import matplotlib.pyplot as plt
            fig, axes = plt.subplots(2, 1, figsize=(12, 8))

            axes[0].hist(all_gammas_cat.numpy(), bins=80, color='steelblue', edgecolor='black', alpha=0.7)
            for r, th in zip(prune_ratios, thresholds):
                axes[0].axvline(th, linestyle='--', label=f'Prune {int(r*100)}% (th={th:.3f})')
            axes[0].set_title('Global BN |gamma| Distribution')
            axes[0].set_xlabel('|gamma|')
            axes[0].set_ylabel('Channel Count')
            axes[0].legend()

            data_to_plot = [info['gamma'].numpy() for info in bn_layers]
            labels = [f"C{info['conv_idx']}\n({info['channels']})" for info in bn_layers]
            axes[1].boxplot(data_to_plot, labels=labels, showfliers=False)
            axes[1].set_title('Per-Layer BN |gamma| Distribution')
            axes[1].set_ylabel('|gamma|')
            axes[1].grid(axis='y', linestyle='--', alpha=0.5)

            plt.tight_layout()
            plt.savefig('bn_gamma_analysis.png', dpi=150)
        except ImportError:
            print("matplotlib is not installed, skipping plot.")


if __name__ == '__main__':
    model = VGG16_quant()

    # Point to 'result/vgg16_quant_l1_step2/checkpoint.pth' (or 'result/vgg16_quant/model_best.pth.tar')
    ckpt_path = 'result/vgg16_quant_l1_step2/checkpoint.pth'
    load_checkpoint(model, ckpt_path)

    analyze_bn_gamma(model, prune_ratios=(0.5, 0.7, 0.8), plot=True)