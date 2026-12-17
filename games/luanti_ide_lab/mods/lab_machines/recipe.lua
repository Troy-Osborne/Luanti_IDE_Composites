-- Declarative assembly from existing v1 trees. No storage or world effects.
return function(model)
    local R={}
    -- Extract an entire rooted branch without mutating its source. Positions
    -- remain in the original frame until compose aligns the two anchors.
    function R.branch(source,root)
        local tree,why=model.validate(source)
        if not tree then return nil,why end
        if not tree.parts[root] then return nil,"unknown_branch" end
        local b={version=1,core=root,parts={[root]=tree.parts[root]},joints={}}
        for _,j in ipairs(tree.joints) do
            if b.parts[j.a] then
                b.parts[j.b]=tree.parts[j.b]
                b.joints[#b.joints+1]=j
            end
        end
        return model.validate(b)
    end

    function R.compile(spec,resolve)
        if type(spec)~="table" or spec.version~=1 or type(spec.mounts)~="table"
          or #spec.mounts>8 or type(spec.base)~="string" then return nil,"invalid_recipe" end
        for k in pairs(spec.mounts) do
            if type(k)~="number" or k%1~=0 or k<1 or k>#spec.mounts then return nil,"invalid_mounts" end
        end
        local b,why=model.validate(resolve(spec.base))
        if not b then return nil,why end
        for _,m in ipairs(spec.mounts) do
            if type(m)~="table" or type(m.source)~="string" then return nil,"invalid_mount" end
            local child=resolve(m.source)
            if m.root~=nil then
                child,why=R.branch(child,m.root)
                if not child then return nil,why end
            end
            b,why=model.compose(b,child,m.parent,m.anchor,m.child_anchor,m.prefix)
            if not b then return nil,why end
        end
        return b
    end

    -- Evaluate actual poses with one independent input at a time, including
    -- changes propagated through fixed descendants of an articulated joint.
    function R.evaluate(b)
        local origin={x=0,y=0,z=0}
        local rest,why=model.pose(b,origin,0,{})
        if not rest then return nil,why end
        local metrics={parts=0,moving_tool=false}
        for _ in pairs(rest) do metrics.parts=metrics.parts+1 end
        for _,j in ipairs(b.joints or {}) do
            if j.kind~="fixed" then
                local trial,err=model.pose(b,origin,0,{[j.id]=1})
                if not trial then return nil,err end
                for id,p in pairs(trial) do
                    local q=rest[id]
                    if p.role=="tool" and (math.abs(p.yaw-q.yaw)>.001 or
                       math.abs(p.position.x-q.position.x)+math.abs(p.position.z-q.position.z)>.001) then
                        metrics.moving_tool=true
                    end
                end
            end
        end
        return metrics
    end

    -- A finite design space for the first experiment. No new geometry.
    function R.catalog()
        local out={}
        for _,base in ipairs({"rover","mech"}) do
            for _,branch in ipairs({{"skiff","scanner"},{"skiff","mast"},{"skiff","cab"},{"crawler","turret"}}) do
                local mount={source=branch[1],root=branch[2],parent=base=="rover" and "cab" or "head",
                             anchor="top",child_anchor="bottom",prefix="pod"}
                out[#out+1]={version=1,base=base,mounts={mount}}
            end
        end
        return out
    end
    return R
end
