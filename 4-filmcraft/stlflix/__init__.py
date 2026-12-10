"""STLFLIX_EDITOR · ferramentas de edição de VSL 9:16 no FilmCraft.

Uso: python -m stlflix --projeto projetos/<VSL> <comando> ...   (python -m stlflix -h lista os comandos)
"""
__version__ = "0.1.0"

# O PATH desta janela pode estar velho (ferramentas instaladas depois que o app do Claude abriu): relê o do Windows.
from .caminhos import atualizar_path as _atualizar_path

_atualizar_path()
