#!/usr/bin/env python3
"""本番専用作業ディレクトリを生成する。通信しない。"""
import argparse
from common import generate, guarded_main


def main():
    argparse.ArgumentParser(description=__doc__).parse_args()
    generate()
    print('生成しました: .build/P-21/production/supabase/config.jsonc（秘密の値なし）')


if __name__ == '__main__':
    guarded_main(main)
