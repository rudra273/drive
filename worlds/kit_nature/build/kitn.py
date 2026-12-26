"""Shared by the nature kit scripts. Reuses the city kit's mesh helpers (kitlib) and the coast world's PNG writer."""
import sys, os; sys.dont_write_bytecode=True
HERE=os.path.dirname(os.path.abspath(__file__)); ROOT=os.path.abspath(os.path.join(HERE,"..","..","..")); RAW=os.path.join(HERE,"raw"); KIT=os.path.dirname(HERE); TEX=os.path.join(KIT,"tex")
sys.path.append(os.path.join(ROOT,"worlds","kit_city","build")); sys.path.append(os.path.join(ROOT,"world","build"))
import json, math, numpy as np, kitlib
from meshlib import MB, write_png
kitlib.RAW=RAW
from kitlib import B, Out
RUBBLE,BRICK,WHITE,TIMBER,BOARD,SLATE,TILE,THATCH,SNOW,CORR,LOG,DRY,STRAW,BEAM,PAINT,SIGN,W_COT,_1,W_LAN,_2,W_ALP,_3,W_LOU,_4,DOOR,PLANK,W_BAY,_5=range(28)
