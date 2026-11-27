# SMIEF-Hybrid-Pore-Analysis
MATLAB implementation of a morphology-informed ellipse–circle hybrid decomposition method for quantitative pore characterization of porous materials.

This repository provides the MATLAB implementation of the Sequential Maximum Inscribed Ellipse–Circle Filling (SMIEF) method for quantitative characterization of complex pore structures from digital binary images.

The framework consists of three sequential stages:
- Maximum-inscribed digital ellipse filling.
- Maximum-inscribed digital circle filling of residual pore space.
- Pixel-level residual closure using minimum circular elements.
The method enables simultaneous characterization of pore size, shape, and orientation while preserving pore-area conservation.

- MATLAB (R2019b or later recommended)
- Image Processing Toolbox


`main_SMIEF_hybrid_pore_analysis.m`
The main program contains the core algorithm, parameter settings, geometric element extraction, data export, and basic visualization functions.


1. Download or clone this repository.
2. Open MATLAB and navigate to the repository folder.
3. Open `main_SMIEF_hybrid_pore_analysis.m`.
4. Configure the input and geometric search parameters as required.
5. Run the script and select the input binary pore image.
6. The computational results will be automatically exported to the output folder.

The input is a two-dimensional binary image representing the pore and solid phases.

The default convention is:

- White pixels: pore space.
- Black pixels: solid phase.

The pore-phase convention can be modified in the main program.

The geometric search parameters can be configured directly in the main program, including:

- Minimum ellipse semi-minor axis.
- Ellipse aspect-ratio search range.
- Orientation search interval.
- Semi-minor-axis search step.
- Maximum number of candidate centers.
- Minimum circle radius.
- Maximum number of filling iterations.
- Physical pixel size.
- These parameters can be adjusted according to the image resolution, pore morphology, and computational requirements.
