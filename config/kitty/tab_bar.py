import os
import subprocess
from kitty.fast_data_types import Screen, get_options
from kitty.tab_bar import DrawData, ExtraData, TabBarData, draw_tab_with_powerline

def get_git_info(path):
    try:
        # Get project name (root folder of git repo)
        project = subprocess.check_output(
            ["git", "-C", path, "rev-parse", "--show-toplevel"],
            stderr=subprocess.STDOUT
        ).decode("utf-8").strip().split("/")[-1]
        
        # Get branch name
        branch = subprocess.check_output(
            ["git", "-C", path, "rev-parse", "--abbrev-ref", "HEAD"],
            stderr=subprocess.STDOUT
        ).decode("utf-8").strip()
        
        return f"  {project}/{branch}"
    except:
        return ""

def draw_tab(
    draw_data: DrawData, screen: Screen, tab: TabBarData,
    before: int, max_title_length: int, index: int, is_last: bool,
    extra_data: ExtraData
) -> int:
    # Get current directory from kitty's internal state
    cwd = tab.active_wd
    git_info = get_git_info(cwd)
    
    # Update title to: [Folder] GitBranch
    basename = os.path.basename(cwd) if cwd else "shell"
    tab = tab._replace(title=f"{basename}{git_info}")
    
    return draw_tab_with_powerline(
        draw_data, screen, tab, before, max_title_length, index, is_last, extra_data
    )
