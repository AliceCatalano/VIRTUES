%% claude_scr_rep_lines.m
% SCR mean amplitude (baseline-corrected) vs repetition, per level, NHF | HF. Uses claude_metric_rep_lines.
clear; clc; close all; cfg = config(); r = cfg.output_root;
f = 'eda_features_after5s.mat'; col = 'scr_mean_amp_bc';
lab = 'SCR mean amplitude (bc)';
L = load(fullfile(r,f),'T');
if all(~isfinite(L.T.(col))), col = 'scr_mean_amp'; lab = 'SCR mean amplitude (uS), no resting reference'; end   % e.g. a subject without a resting block
T = claude_apply_exclusions(L.T,f,col);
M = claude_metric_matrices(T,col);
claude_metric_rep_lines(M,lab,fullfile(r,'Claude_outputs','scr_rep_lines'),col);
