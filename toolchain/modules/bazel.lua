function startup_options(output_user_root)
    return {"--nohome_rc", "--nosystem_rc", "--output_user_root=" .. output_user_root}
end
